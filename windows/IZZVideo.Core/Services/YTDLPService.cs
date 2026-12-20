using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Net.Http;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.Json;
using IZZVideo.Core.Models;

namespace IZZVideo.Core.Services;

public interface IPlatformServices
{
    void RunOnMainThread(Action action);
    string? GetClipboardText();
    void SetClipboardText(string text);
    string? PickCookiesFile(string? initialPath);
    string? PickOutputFolder(string? initialPath, string? promptMessage = null);
    void OpenUrl(string url);
    void OpenFolderOrRevealFile(string folderPath, string? filePathToSelect = null);
    void ActivateMainWindow();
}

public sealed class HeadlessPlatformServices : IPlatformServices
{
    public void RunOnMainThread(Action action) => action();
    public string? GetClipboardText() => null;
    public void SetClipboardText(string text) { }
    public string? PickCookiesFile(string? initialPath) => null;
    public string? PickOutputFolder(string? initialPath, string? promptMessage = null) => null;
    public void OpenUrl(string url) { }
    public void OpenFolderOrRevealFile(string folderPath, string? filePathToSelect = null) { }
    public void ActivateMainWindow() { }
}

public sealed class AppSettingsData
{
    public string SelectedPreset { get; set; } = "bestMP4";
    public string ThemeMode { get; set; } = "signalGlass";
    public string RunMode { get; set; } = "windowAndTray";
    public string CookieBrowser { get; set; } = "chrome";
    public string CookiesFilePath { get; set; } = string.Empty;
    public string OutputFolderPath { get; set; } = string.Empty;
    public FolderRoutingConfig? FolderRouting { get; set; }
    public DownloadCustomization? Customization { get; set; }
    public bool KeepRunningInTray { get; set; } = true;
    public bool AutoBringToFrontOnGrab { get; set; } = false;
    public bool AutoMonitorClipboard { get; set; } = false;
}

public sealed class YTDLPService : INotifyPropertyChanged, IDisposable
{
    public const string CreatorInstagramUrl = "https://www.instagram.com/izzedits.ai/";

    private static readonly HttpClient ThumbnailHttpClient = new()
    {
        Timeout = TimeSpan.FromSeconds(20)
    };

    static YTDLPService()
    {
        ThumbnailHttpClient.DefaultRequestHeaders.TryAddWithoutValidation(
            "User-Agent",
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
        );
    }

    private readonly IPlatformServices _platform;
    private readonly string _settingsFilePath;
    private readonly string _historyFilePath;
    private readonly AppSettingsData _settings;

    private CancellationTokenSource? _autoFetchCts;
    private CancellationTokenSource? _activeFetchCts;
    private ActiveProcessHandle? _activeFetchHandle;
    private CancellationTokenSource? _activeDownloadCts;
    private ActiveProcessHandle? _activeDownloadHandle;
    private CancellationTokenSource? _thumbnailCts;
    private CancellationTokenSource? _clipboardMonitorCts;
    private string? _lastSeenClipboard;
    private LocalBridgeServer? _bridgeServer;

    private bool _isApplyingExtensionState;
    private string? _lastDeepLinkUrl;
    private DateTimeOffset? _lastDeepLinkAt;
    private string? _lastFetchedKey;
    private string? _capturedOutputPath;
    private readonly List<string> _activeDownloadLines = new();
    private int _streamIndex;
    private string _currentStreamLabel = "Downloading...";
    private string? _requestReferer;
    private string? _requestUserAgent;
    private string? _requestPageTitle;
    private List<string> _requestFallbackStreams = new();

    private string _urlInput = string.Empty;
    private FormatPreset _selectedPreset;
    private AppThemeMode _themeMode;
    private AppRunMode _runMode;
    private CookieBrowser _cookieBrowser;
    private string _cookiesFilePath;
    private FolderRoutingConfig _folderRouting;
    private DownloadCustomization _customization;
    private bool _keepRunningInTray;
    private bool _autoBringToFrontOnGrab;
    private bool _autoMonitorClipboard;

    private VideoMetadata? _metadata;
    private byte[]? _thumbnailBytes;
    private bool _isFetchingInfo;
    private bool _isDownloadingThumbnail;
    private string? _thumbnailStatusMessage;
    private string? _lastSavedThumbnailPath;
    private string? _fetchErrorMessage;
    private string? _cookieFallbackNotice;
    private string? _extensionCookiesPath;
    private string? _extensionCookiesSummary;
    private DownloadStage _stage = DownloadStage.Idle();
    private DownloadProgress _progress = new();
    private bool _isLogDrawerOpen;
    private bool _isBridgeListening;
    private int _bridgePort = LocalBridgeServer.DefaultPort;
    private string? _bridgeErrorMessage;
    private int _bridgeRequestsCount;
    private string? _ytDlpVersionText;
    private bool _isUpdatingYtDlp;

    public event PropertyChangedEventHandler? PropertyChanged;

    public ToolPaths ToolPaths { get; }
    public ObservableCollection<LogEntry> Logs { get; } = new();
    public ObservableCollection<QueuedGrabRequest> DownloadQueue { get; } = new();
    public ObservableCollection<DownloadHistoryItem> DownloadHistory { get; } = new();

    public YTDLPService(
        ToolPaths? toolPaths = null,
        IPlatformServices? platform = null,
        string? settingsFilePath = null,
        bool startBrowserBridge = false)
    {
        ToolPaths = toolPaths ?? new ToolPaths();
        _platform = platform ?? new HeadlessPlatformServices();
        var dataDir = settingsFilePath != null ? Path.GetDirectoryName(settingsFilePath)! : AppDataDirectory();
        _settingsFilePath = settingsFilePath ?? Path.Combine(dataDir, "settings.json");
        _historyFilePath = Path.Combine(dataDir, "history.json");
        _settings = LoadSettings(_settingsFilePath);

        _selectedPreset = FormatPresetExtensions.FromWireValue(_settings.SelectedPreset) ?? FormatPreset.BestMP4;
        _themeMode = AppThemeModeExtensions.FromWireValue(_settings.ThemeMode);
        _runMode = AppRunModeExtensions.FromWireValue(_settings.RunMode);
        _cookieBrowser = CookieBrowserExtensions.FromWireValue(_settings.CookieBrowser) ?? CookieBrowser.Chrome;
        _cookiesFilePath = _settings.CookiesFilePath ?? string.Empty;

        var defaultOut = !string.IsNullOrWhiteSpace(_settings.OutputFolderPath)
            ? _settings.OutputFolderPath
            : DefaultDownloadsPath();

        _folderRouting = _settings.FolderRouting ?? new FolderRoutingConfig { DefaultFolder = defaultOut };
        if (string.IsNullOrWhiteSpace(_folderRouting.DefaultFolder))
            _folderRouting.DefaultFolder = defaultOut;

        _customization = _settings.Customization ?? new DownloadCustomization();
        _keepRunningInTray = _settings.KeepRunningInTray;
        _autoBringToFrontOnGrab = _settings.AutoBringToFrontOnGrab;
        _autoMonitorClipboard = _settings.AutoMonitorClipboard;

        LoadHistory();

        if (startBrowserBridge)
        {
            StartBrowserBridge();
            _ = RefreshYtDlpVersionAsync();
        }
        UpdateClipboardMonitorState();
    }

    public static string DefaultDownloadsPath()
    {
        var userProfile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (!string.IsNullOrEmpty(userProfile))
            return Path.Combine(userProfile, "Downloads");
        return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "Downloads");
    }

    public static string AppDataDirectory()
    {
        var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if (string.IsNullOrEmpty(localAppData)) localAppData = Path.GetTempPath();
        return Path.Combine(localAppData, "IZZ Video");
    }

    public static string? BundledBrowserExtensionDirectory()
    {
        var appBundled = Path.Combine(AppContext.BaseDirectory, "BrowserExtension");
        if (File.Exists(Path.Combine(appBundled, "manifest.json"))) return appBundled;

        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        for (var i = 0; i < 7 && dir != null; i++)
        {
            var candidate = Path.Combine(dir.FullName, "browser-extension");
            if (File.Exists(Path.Combine(candidate, "manifest.json"))) return candidate;
            dir = dir.Parent;
        }
        return null;
    }

    public static string InstalledExtensionDirectory() =>
        Path.Combine(AppDataDirectory(), "IZZVideo-BrowserExtension");

    public string UrlInput
    {
        get => _urlInput;
        set
        {
            if (SetField(ref _urlInput, value ?? string.Empty))
            {
                OnPropertyChanged(nameof(CanFetchInfo));
                OnPropertyChanged(nameof(CanStartDownload));
                HandleUrlTextChanged(_urlInput);
            }
        }
    }

    public FormatPreset SelectedPreset
    {
        get => _selectedPreset;
        set
        {
            if (SetField(ref _selectedPreset, value))
            {
                _settings.SelectedPreset = value.WireValue();
                SaveSettings();
                OnPropertyChanged(nameof(PresetSubtitle));
                OnPropertyChanged(nameof(DownloadButtonTitle));
                OnPropertyChanged(nameof(DownloadButtonBadge));
                NotifyRoutingPropertiesChanged();
            }
        }
    }

    public AppThemeMode ThemeMode
    {
        get => _themeMode;
        set
        {
            if (SetField(ref _themeMode, value))
            {
                _settings.ThemeMode = value.WireValue();
                SaveSettings();
            }
        }
    }

    public AppRunMode RunMode
    {
        get => _runMode;
        set
        {
            if (SetField(ref _runMode, value))
            {
                _settings.RunMode = value.WireValue();
                SaveSettings();
            }
        }
    }

    public CookieBrowser CookieBrowser
    {
        get => _cookieBrowser;
        set
        {
            if (SetField(ref _cookieBrowser, value))
            {
                _settings.CookieBrowser = value.WireValue();
                SaveSettings();
                if (!_isApplyingExtensionState)
                {
                    ExtensionCookiesPath = null;
                    ExtensionCookiesSummary = null;
                }
                CookieFallbackNotice = null;
                _lastFetchedKey = null;
                OnPropertyChanged(nameof(CookieHelperText));
            }
        }
    }

    public string CookiesFilePath
    {
        get => _cookiesFilePath;
        set
        {
            if (SetField(ref _cookiesFilePath, value ?? string.Empty))
            {
                _settings.CookiesFilePath = _cookiesFilePath;
                SaveSettings();
                if (!_isApplyingExtensionState)
                {
                    ExtensionCookiesPath = null;
                    ExtensionCookiesSummary = null;
                }
                _lastFetchedKey = null;
                OnPropertyChanged(nameof(HasValidCookiesFile));
                OnPropertyChanged(nameof(DisplayCookiesFileName));
            }
        }
    }

    public FolderRoutingConfig FolderRouting => _folderRouting;
    public DownloadCustomization Customization => _customization;

    public string OutputFolderPath
    {
        get => _folderRouting.DefaultFolder;
        set
        {
            if (_folderRouting.DefaultFolder != (value ?? string.Empty))
            {
                _folderRouting.DefaultFolder = value ?? string.Empty;
                PersistFolderRoutingAndNotify();
            }
        }
    }

    public void PersistFolderRoutingAndNotify()
    {
        _settings.OutputFolderPath = _folderRouting.DefaultFolder;
        _settings.FolderRouting = _folderRouting;
        SaveSettings();
        NotifyRoutingPropertiesChanged();
    }

    public void PersistCustomization()
    {
        _settings.Customization = _customization;
        SaveSettings();
        OnPropertyChanged(nameof(DownloadButtonTitle));
    }

    private void NotifyRoutingPropertiesChanged()
    {
        OnPropertyChanged(nameof(FolderRouting));
        OnPropertyChanged(nameof(OutputFolderPath));
        OnPropertyChanged(nameof(ResolvedDestination));
        OnPropertyChanged(nameof(ActiveOutputFolderPath));
        OnPropertyChanged(nameof(IsOutputFolderAvailable));
        OnPropertyChanged(nameof(DisplayOutputFolder));
    }

    public (FolderRoutingCategory Category, string Path, bool IsCustomRoute) ResolvedDestination =>
        _folderRouting.ResolveDestination(_selectedPreset, _metadata);

    public string ActiveOutputFolderPath => ResolvedDestination.Path;

    public bool KeepRunningInTray
    {
        get => _keepRunningInTray;
        set
        {
            if (SetField(ref _keepRunningInTray, value))
            {
                _settings.KeepRunningInTray = value;
                SaveSettings();
            }
        }
    }

    public bool AutoBringToFrontOnGrab
    {
        get => _autoBringToFrontOnGrab;
        set
        {
            if (SetField(ref _autoBringToFrontOnGrab, value))
            {
                _settings.AutoBringToFrontOnGrab = value;
                SaveSettings();
            }
        }
    }

    public bool AutoMonitorClipboard
    {
        get => _autoMonitorClipboard;
        set
        {
            if (SetField(ref _autoMonitorClipboard, value))
            {
                _settings.AutoMonitorClipboard = value;
                SaveSettings();
                UpdateClipboardMonitorState();
            }
        }
    }

    public VideoMetadata? Metadata
    {
        get => _metadata;
        private set
        {
            if (SetField(ref _metadata, value))
            {
                OnPropertyChanged(nameof(CanDownloadThumbnail));
                NotifyRoutingPropertiesChanged();
            }
        }
    }

    public byte[]? ThumbnailBytes { get => _thumbnailBytes; private set => SetField(ref _thumbnailBytes, value); }
    public bool IsFetchingInfo { get => _isFetchingInfo; private set => SetField(ref _isFetchingInfo, value); }
    public bool IsDownloadingThumbnail
    {
        get => _isDownloadingThumbnail;
        private set { if (SetField(ref _isDownloadingThumbnail, value)) OnPropertyChanged(nameof(CanDownloadThumbnail)); }
    }
    public string? ThumbnailStatusMessage { get => _thumbnailStatusMessage; private set => SetField(ref _thumbnailStatusMessage, value); }
    public string? LastSavedThumbnailPath { get => _lastSavedThumbnailPath; private set => SetField(ref _lastSavedThumbnailPath, value); }
    public string? FetchErrorMessage { get => _fetchErrorMessage; private set => SetField(ref _fetchErrorMessage, value); }
    public string? CookieFallbackNotice { get => _cookieFallbackNotice; private set => SetField(ref _cookieFallbackNotice, value); }
    public string? ExtensionCookiesPath { get => _extensionCookiesPath; private set => SetField(ref _extensionCookiesPath, value); }
    public string? ExtensionCookiesSummary { get => _extensionCookiesSummary; private set => SetField(ref _extensionCookiesSummary, value); }

    public DownloadStage Stage
    {
        get => _stage;
        private set
        {
            if (SetField(ref _stage, value))
            {
                OnPropertyChanged(nameof(CanFetchInfo));
                OnPropertyChanged(nameof(CanStartDownload));
            }
        }
    }

    public DownloadProgress Progress { get => _progress; private set => SetField(ref _progress, value); }
    public bool IsLogDrawerOpen { get => _isLogDrawerOpen; set => SetField(ref _isLogDrawerOpen, value); }
    public bool IsBridgeListening { get => _isBridgeListening; private set => SetField(ref _isBridgeListening, value); }
    public int BridgePort { get => _bridgePort; private set => SetField(ref _bridgePort, value); }
    public string? BridgeErrorMessage { get => _bridgeErrorMessage; private set => SetField(ref _bridgeErrorMessage, value); }
    public int BridgeRequestsCount { get => _bridgeRequestsCount; private set => SetField(ref _bridgeRequestsCount, value); }
    public string? YtDlpVersionText { get => _ytDlpVersionText; private set => SetField(ref _ytDlpVersionText, value); }
    public bool IsUpdatingYtDlp { get => _isUpdatingYtDlp; private set => SetField(ref _isUpdatingYtDlp, value); }

    public bool HasValidCookiesFile => !string.IsNullOrEmpty(_cookiesFilePath) && File.Exists(_cookiesFilePath);
    public string DisplayCookiesFileName => string.IsNullOrEmpty(_cookiesFilePath) ? "No cookies.txt selected" : Path.GetFileName(_cookiesFilePath);
    public bool IsOutputFolderAvailable => !string.IsNullOrEmpty(ActiveOutputFolderPath) && Directory.Exists(ActiveOutputFolderPath);
    public string DisplayOutputFolder => AbbreviatedPath(ActiveOutputFolderPath);

    public static string AbbreviatedPath(string path)
    {
        if (string.IsNullOrWhiteSpace(path)) return "~";
        var userHome = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (!string.IsNullOrEmpty(userHome) && path.Equals(userHome, StringComparison.OrdinalIgnoreCase)) return "~";
        if (!string.IsNullOrEmpty(userHome) && path.StartsWith(userHome + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
            return "~" + path[userHome.Length..];
        return path;
    }

    public bool CanFetchInfo => ToolPaths.YtDlpAvailable && !Stage.IsActive && YTDLPParser.IsValidSupportedUrl(_urlInput);
    public bool CanStartDownload => ToolPaths.YtDlpAvailable && !Stage.IsActive && YTDLPParser.IsValidSupportedUrl(_urlInput);
    public bool CanDownloadThumbnail => Metadata?.ThumbnailUrl != null && !IsDownloadingThumbnail;

    public string PresetSubtitle => _selectedPreset.Subtitle();
    public string CookieHelperText => _cookieBrowser.HelperText();
    public string DownloadButtonTitle => _customization.TrimEnabled ? $"Download Trimmed {_selectedPreset.ShortLabel()}" : $"Download {_selectedPreset.ShortLabel()}";
    public string DownloadButtonBadge => $"{_selectedPreset.BadgeText()} → {ResolvedDestination.Category.ShortTag()}";

    public void OpenCreatorInstagram() => _platform.OpenUrl(CreatorInstagramUrl);

    public void ChooseCookiesFile()
    {
        var picked = _platform.PickCookiesFile(_cookiesFilePath);
        if (!string.IsNullOrWhiteSpace(picked))
        {
            CookiesFilePath = picked;
            CookieBrowser = CookieBrowser.CookiesFile;
            if (YTDLPParser.IsValidSupportedUrl(_urlInput) && !Stage.IsActive)
                _ = FetchInfoAsync(force: true);
        }
    }

    public void ChooseOutputFolder()
    {
        var picked = _platform.PickOutputFolder(_folderRouting.DefaultFolder, "Choose your default fallback download folder.");
        if (!string.IsNullOrWhiteSpace(picked))
        {
            OutputFolderPath = picked;
        }
    }

    public void ChooseFolderForCategory(FolderRoutingCategory category)
    {
        var current = _folderRouting.GetCustomPath(category);
        var start = !string.IsNullOrWhiteSpace(current) ? current : _folderRouting.DefaultFolder;
        var picked = _platform.PickOutputFolder(start, $"Choose save folder for {category.Label()}");
        if (!string.IsNullOrWhiteSpace(picked))
        {
            _folderRouting.SetCustomPath(category, picked);
            PersistFolderRoutingAndNotify();
        }
    }

    public void ResetFolderForCategory(FolderRoutingCategory category)
    {
        _folderRouting.SetCustomPath(category, string.Empty);
        PersistFolderRoutingAndNotify();
    }

    public void OpenFolderForCategory(FolderRoutingCategory category)
    {
        var custom = _folderRouting.GetCustomPath(category);
        var target = !string.IsNullOrWhiteSpace(custom) ? custom : _folderRouting.DefaultFolder;
        try { Directory.CreateDirectory(target); } catch { }
        _platform.OpenFolderOrRevealFile(target);
    }

    public void SetupOrganizedFolders()
    {
        var baseDir = Path.Combine(DefaultDownloadsPath(), "IZZ Video");
        _folderRouting.SmartRoutingEnabled = true;
        _folderRouting.DefaultFolder = baseDir;
        foreach (var cat in Enum.GetValues<FolderRoutingCategory>())
        {
            var sub = Path.Combine(baseDir, cat.SubfolderName());
            try { Directory.CreateDirectory(sub); } catch { }
            _folderRouting.SetCustomPath(cat, sub);
        }
        PersistFolderRoutingAndNotify();
        AppendLog(LogLevel.Info, $"Configured smart folders under {baseDir}");
    }

    public void OpenOutputFolder()
    {
        if (Stage.Kind == DownloadStageKind.Completed && !string.IsNullOrEmpty(Stage.OutputPath) && File.Exists(Stage.OutputPath))
        {
            _platform.OpenFolderOrRevealFile(Path.GetDirectoryName(Stage.OutputPath) ?? ActiveOutputFolderPath, Stage.OutputPath);
            return;
        }
        try { Directory.CreateDirectory(ActiveOutputFolderPath); } catch { }
        _platform.OpenFolderOrRevealFile(ActiveOutputFolderPath);
    }

    public void PasteFromClipboardAndFetch()
    {
        var clip = _platform.GetClipboardText()?.Trim();
        if (string.IsNullOrEmpty(clip)) return;

        _requestReferer = null;
        _requestUserAgent = null;
        _requestPageTitle = null;
        _requestFallbackStreams.Clear();

        _isApplyingExtensionState = true;
        UrlInput = clip;
        _isApplyingExtensionState = false;

        if (YTDLPParser.IsValidSupportedUrl(clip))
        {
            _autoFetchCts?.Cancel();
            _ = FetchInfoAsync(force: true);
        }
    }

    public void ClearExtensionCookies()
    {
        ExtensionCookiesPath = null;
        ExtensionCookiesSummary = null;
        _lastFetchedKey = null;
    }

    public void ClearUrl()
    {
        _autoFetchCts?.Cancel();
        _activeFetchHandle?.Cancel();
        _activeFetchCts?.Cancel();
        _thumbnailCts?.Cancel();

        _isApplyingExtensionState = true;
        UrlInput = string.Empty;
        _isApplyingExtensionState = false;

        Metadata = null;
        ThumbnailBytes = null;
        FetchErrorMessage = null;
        CookieFallbackNotice = null;
        ExtensionCookiesPath = null;
        ExtensionCookiesSummary = null;
        LastSavedThumbnailPath = null;
        ThumbnailStatusMessage = null;
        _requestReferer = null;
        _requestUserAgent = null;
        _requestPageTitle = null;
        _requestFallbackStreams.Clear();
        IsFetchingInfo = false;
        _lastFetchedKey = null;

        if (Stage.Kind == DownloadStageKind.Failed)
            Stage = DownloadStage.Idle();
    }

    private void HandleUrlTextChanged(string newValue)
    {
        _autoFetchCts?.Cancel();
        FetchErrorMessage = null;
        LastSavedThumbnailPath = null;
        ThumbnailStatusMessage = null;
        if (Stage.Kind == DownloadStageKind.Failed) Stage = DownloadStage.Idle();

        if (!_isApplyingExtensionState)
        {
            _requestReferer = null;
            _requestUserAgent = null;
            _requestPageTitle = null;
            _requestFallbackStreams.Clear();
        }

        var normalized = YTDLPParser.NormalizedUrlString(newValue);
        if (string.IsNullOrEmpty(normalized))
        {
            Metadata = null;
            ThumbnailBytes = null;
            _lastFetchedKey = null;
            CookieFallbackNotice = null;
            return;
        }

        if (!YTDLPParser.IsValidSupportedUrl(normalized) || Stage.IsActive) return;

        var fetchKey = $"{normalized}|{CookieBrowser.WireValue()}|{CookiesFilePath}";
        if (fetchKey == _lastFetchedKey) return;

        // Instant preview trigger (~120ms debounce) right after paste
        var cts = new CancellationTokenSource();
        _autoFetchCts = cts;
        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(120, cts.Token).ConfigureAwait(false);
                _platform.RunOnMainThread(() => _ = FetchInfoAsync(force: false));
            }
            catch (OperationCanceledException) { }
        });
    }

    private (CookieBrowser Browser, string? FilePath, string DisplayName) EffectiveCookieSettings()
    {
        if (!string.IsNullOrEmpty(ExtensionCookiesPath) && File.Exists(ExtensionCookiesPath))
            return (CookieBrowser.CookiesFile, ExtensionCookiesPath, ExtensionCookiesSummary ?? "Browser Extension");
        return (CookieBrowser, CookiesFilePath, CookieBrowser.DisplayName());
    }

    public async Task FetchInfoAsync(bool force = true)
    {
        var normalized = YTDLPParser.NormalizedUrlString(_urlInput);
        if (!YTDLPParser.IsValidSupportedUrl(normalized))
        {
            FetchErrorMessage = "Enter a valid HTTP/HTTPS website or video URL.";
            return;
        }
        if (!ToolPaths.YtDlpAvailable)
        {
            FetchErrorMessage = "yt-dlp executable not found.";
            return;
        }

        var cookieSettings = EffectiveCookieSettings();
        if (cookieSettings.Browser == CookieBrowser.CookiesFile &&
            (string.IsNullOrEmpty(cookieSettings.FilePath) || !File.Exists(cookieSettings.FilePath)))
        {
            FetchErrorMessage = "No readable cookies.txt file selected.";
            return;
        }

        var fetchKey = $"{normalized}|{cookieSettings.Browser.WireValue()}|{cookieSettings.FilePath ?? ""}|{_requestReferer ?? ""}";
        if (!force && fetchKey == _lastFetchedKey && Metadata != null) return;

        _autoFetchCts?.Cancel();
        _activeFetchHandle?.Cancel();
        _activeFetchCts?.Cancel();
        _thumbnailCts?.Cancel();

        FetchErrorMessage = null;
        CookieFallbackNotice = null;
        if (Stage.Kind == DownloadStageKind.Failed) Stage = DownloadStage.Idle();

        IsFetchingInfo = true;
        _lastFetchedKey = fetchKey;

        var cts = new CancellationTokenSource();
        _activeFetchCts = cts;
        var env = YTDLPParser.BuildEnvironment(additionalBinDirectory: ToolPaths.BundledBinDirectory);
        var fallbackStreams = _requestFallbackStreams.ToList();
        var referer = _requestReferer;
        var userAgent = _requestUserAgent;

        try
        {
            var outcome = await RunFetchPassWithCookieFallbackAsync(
                normalized, cookieSettings.Browser, cookieSettings.DisplayName, cookieSettings.FilePath,
                referer, userAgent, ToolPaths.YtDlpPath, ToolPaths.FfmpegDirectoryPath, env, cts.Token);

            if (outcome.Cancelled || cts.IsCancellationRequested)
            {
                IsFetchingInfo = false;
                return;
            }

            if (outcome.ExitCode != 0 && YTDLPParser.IsExtractorFallbackEligibleError(outcome.StderrLines))
            {
                foreach (var streamUrl in fallbackStreams.Where(s => s != normalized).Take(2))
                {
                    AppendLog(LogLevel.Info, $"Trying sniffed stream for preview: {streamUrl}");
                    var fallbackOutcome = await RunFetchPassWithCookieFallbackAsync(
                        streamUrl, cookieSettings.Browser, cookieSettings.DisplayName, cookieSettings.FilePath,
                        referer ?? normalized, userAgent, ToolPaths.YtDlpPath, ToolPaths.FfmpegDirectoryPath, env, cts.Token);

                    if (fallbackOutcome.Cancelled || cts.IsCancellationRequested)
                    {
                        IsFetchingInfo = false;
                        return;
                    }

                    outcome = fallbackOutcome;
                    if (outcome.ExitCode == 0)
                    {
                        _isApplyingExtensionState = true;
                        UrlInput = streamUrl;
                        _requestReferer = referer ?? normalized;
                        _isApplyingExtensionState = false;
                        break;
                    }
                }
            }

            if (outcome.ExitCode == 0)
            {
                var parsed = YTDLPParser.ParseMetadata(outcome.StdoutData);
                Metadata = parsed;
                FetchErrorMessage = null;
                IsFetchingInfo = false;
                AppendLog(LogLevel.Info, $"Preview ready: {parsed.Title} ({parsed.ResolutionLabel ?? parsed.DurationDisplay})");
                _ = LoadThumbnailAsync(parsed.ThumbnailUrl);
            }
            else
            {
                Metadata = null;
                ThumbnailBytes = null;
                IsFetchingInfo = false;
                _lastFetchedKey = null;
                FetchErrorMessage = YTDLPParser.FriendlyErrorMessage(
                    outcome.StderrLines, outcome.ExitCode, cookieSettings.DisplayName, outcome.UsedDirectFallback);
            }
        }
        catch (OperationCanceledException)
        {
            IsFetchingInfo = false;
        }
        catch (Exception ex)
        {
            IsFetchingInfo = false;
            _lastFetchedKey = null;
            FetchErrorMessage = ex.Message;
            AppendLog(LogLevel.Error, ex.Message);
        }
    }

    private async Task<(int ExitCode, byte[] StdoutData, List<string> StderrLines, bool UsedDirectFallback, bool Cancelled)> RunFetchPassWithCookieFallbackAsync(
        string targetUrl,
        CookieBrowser requestedBrowser,
        string requestedBrowserLabel,
        string? cookiesFilePath,
        string? referer,
        string? userAgent,
        string ytDlpPath,
        string ffmpegLocation,
        IDictionary<string, string> env,
        CancellationToken ct)
    {
        var usedDirectFallback = false;
        var args = YTDLPParser.BuildInfoArguments(targetUrl, requestedBrowser, cookiesFilePath, ffmpegLocation, referer, userAgent);
        AppendLog(LogLevel.Command, "$ " + YTDLPParser.ShellCommandPreview(ytDlpPath, args));

        var handle = new ActiveProcessHandle();
        _activeFetchHandle = handle;
        var result = await ProcessRunner.runBufferedAsync(ytDlpPath, args, env, handle, ct);
        if (ct.IsCancellationRequested || handle.IsCancelled)
            return (result.ExitCode, Array.Empty<byte>(), new List<string>(), usedDirectFallback, true);

        var stderrLines = ParseLines(result.StderrData);
        LogStderrLines(stderrLines);

        var canRetryWithoutCookies = requestedBrowser != CookieBrowser.None && requestedBrowser != CookieBrowser.CookiesFile;
        if (result.ExitCode != 0 && canRetryWithoutCookies && YTDLPParser.IsLocalCookieAccessError(stderrLines))
        {
            AppendLog(LogLevel.Warning, $"{requestedBrowserLabel} cookies unavailable locally — retrying directly without cookies...");
            usedDirectFallback = true;
            CookieFallbackNotice = $"{requestedBrowserLabel} cookies locked/missing — ran without cookies";

            args = YTDLPParser.BuildInfoArguments(targetUrl, CookieBrowser.None, null, ffmpegLocation, referer, userAgent);
            AppendLog(LogLevel.Command, "$ " + YTDLPParser.ShellCommandPreview(ytDlpPath, args));

            handle = new ActiveProcessHandle();
            _activeFetchHandle = handle;
            result = await ProcessRunner.runBufferedAsync(ytDlpPath, args, env, handle, ct);
            if (ct.IsCancellationRequested || handle.IsCancelled)
                return (result.ExitCode, Array.Empty<byte>(), new List<string>(), usedDirectFallback, true);

            stderrLines = ParseLines(result.StderrData);
            LogStderrLines(stderrLines);
        }

        return (result.ExitCode, result.StdoutData, stderrLines, usedDirectFallback, false);
    }

    public async Task DownloadCurrentThumbnailAsync(bool revealAfterSave = true)
    {
        if (Metadata?.ThumbnailUrl is not { } thumbUrl || IsDownloadingThumbnail) return;
        IsDownloadingThumbnail = true;
        ThumbnailStatusMessage = null;

        var targetDir = _folderRouting.ResolveThumbnailDirectory(ActiveOutputFolderPath);
        var safeTitle = YTDLPParser.SanitizedOutputFilename(Metadata.Title) ?? $"IZZ-Video-{Metadata.Id}";
        var env = YTDLPParser.BuildEnvironment(additionalBinDirectory: ToolPaths.BundledBinDirectory);

        try
        {
            Directory.CreateDirectory(targetDir);
            var bytes = _thumbnailBytes is { Length: > 0 } cached
                ? cached
                : await ThumbnailHttpClient.GetByteArrayAsync(thumbUrl).ConfigureAwait(false);

            var finalPath = Path.Combine(targetDir, $"{safeTitle} - Thumbnail.jpg");
            var tempPath = Path.Combine(Path.GetTempPath(), $"izz-thumb-{Guid.NewGuid():N}.img");
            await File.WriteAllBytesAsync(tempPath, bytes).ConfigureAwait(false);

            try
            {
                var converted = false;
                if (ToolPaths.FfmpegAvailable)
                {
                    var res = await ProcessRunner.runBufferedAsync(
                        ToolPaths.FfmpegPath,
                        new[] { "-y", "-i", tempPath, "-q:v", "2", finalPath },
                        env
                    ).ConfigureAwait(false);
                    if (res.ExitCode == 0 && File.Exists(finalPath)) converted = true;
                }

                if (!converted)
                {
                    await File.WriteAllBytesAsync(finalPath, bytes).ConfigureAwait(false);
                }

                _platform.RunOnMainThread(() =>
                {
                    LastSavedThumbnailPath = finalPath;
                    ThumbnailStatusMessage = "Saved ✓";
                    AppendLog(LogLevel.Info, $"Saved thumbnail: {finalPath}");
                    if (revealAfterSave) _platform.OpenFolderOrRevealFile(targetDir, finalPath);
                });
            }
            finally
            {
                try { File.Delete(tempPath); } catch { }
            }
        }
        catch (Exception ex)
        {
            _platform.RunOnMainThread(() =>
            {
                ThumbnailStatusMessage = "Failed";
                AppendLog(LogLevel.Error, $"Thumbnail download failed: {ex.Message}");
            });
        }
        finally
        {
            _platform.RunOnMainThread(() => IsDownloadingThumbnail = false);
        }
    }

    public void StartDownload() => _ = StartDownloadAsync();

    public async Task StartDownloadAsync()
    {
        var normalized = YTDLPParser.NormalizedUrlString(_urlInput);
        if (!YTDLPParser.IsValidSupportedUrl(normalized))
        {
            Stage = DownloadStage.Failed("Enter a valid video URL first.");
            return;
        }
        if (!ToolPaths.YtDlpAvailable)
        {
            Stage = DownloadStage.Failed("yt-dlp executable not found.");
            return;
        }

        var cookieSettings = EffectiveCookieSettings();
        if (cookieSettings.Browser == CookieBrowser.CookiesFile &&
            (string.IsNullOrEmpty(cookieSettings.FilePath) || !File.Exists(cookieSettings.FilePath)))
        {
            Stage = DownloadStage.Failed("No readable cookies.txt file selected.");
            return;
        }

        if (Stage.IsActive) return;

        var route = ResolvedDestination;
        var outputDir = route.Path;
        try
        {
            Directory.CreateDirectory(outputDir);
            OnPropertyChanged(nameof(IsOutputFolderAvailable));
        }
        catch (Exception ex)
        {
            Stage = DownloadStage.Failed($"Cannot access {route.Category.ShortTag()} ({outputDir}): {ex.Message}");
            return;
        }

        _autoFetchCts?.Cancel();
        FetchErrorMessage = null;
        _capturedOutputPath = null;
        _activeDownloadLines.Clear();
        _streamIndex = 0;
        _currentStreamLabel = SelectedPreset.IsAudioOnly()
            ? $"Downloading audio → {route.Category.ShortTag()}..."
            : $"Downloading → {route.Category.ShortTag()}...";

        Stage = DownloadStage.Downloading();
        Progress = new DownloadProgress(0, "0%", "--", "--", "", $"Preparing ({route.Category.ShortTag()})...", true);

        var cts = new CancellationTokenSource();
        _activeDownloadCts = cts;

        var preset = SelectedPreset;
        var referer = _requestReferer;
        var userAgent = _requestUserAgent;
        var pageTitle = _requestPageTitle;
        var fallbackStreams = _requestFallbackStreams.ToList();
        var env = YTDLPParser.BuildEnvironment(additionalBinDirectory: ToolPaths.BundledBinDirectory);
        var titleSnap = Metadata?.Title ?? _requestPageTitle ?? normalized;
        var platformSnap = Metadata?.Platform ?? "Web";
        var routeLabel = route.Category.ShortTag();

        try
        {
            var result = await RunDownloadWithCookieFallbackAsync(
                normalized, preset, cookieSettings.Browser, cookieSettings.DisplayName, cookieSettings.FilePath,
                outputDir, referer, userAgent, pageTitle, ToolPaths.YtDlpPath, ToolPaths.FfmpegDirectoryPath, env, cts.Token);

            if (result.Cancelled) return;

            if (result.ExitCode != 0 && YTDLPParser.IsExtractorFallbackEligibleError(_activeDownloadLines))
            {
                foreach (var streamUrl in fallbackStreams.Where(s => s != normalized).Take(2))
                {
                    AppendLog(LogLevel.Info, $"Switching to sniffed stream: {streamUrl}");
                    _capturedOutputPath = null;
                    _activeDownloadLines.Clear();
                    _streamIndex = 0;
                    Progress = new DownloadProgress(0, "0%", "--", "--", "", "Downloading sniffed stream...", true);

                    result = await RunDownloadWithCookieFallbackAsync(
                        streamUrl, preset, cookieSettings.Browser, cookieSettings.DisplayName, cookieSettings.FilePath,
                        outputDir, referer ?? normalized, userAgent, pageTitle, ToolPaths.YtDlpPath, ToolPaths.FfmpegDirectoryPath, env, cts.Token);

                    if (result.Cancelled) return;
                    if (result.ExitCode == 0) break;
                }
            }

            if (result.ExitCode == 0)
            {
                var finalPath = (!string.IsNullOrEmpty(_capturedOutputPath) && File.Exists(_capturedOutputPath))
                    ? _capturedOutputPath
                    : null;
                if (_customization.AlsoSaveThumbnail)
                    RelocateCompanionThumbnail(finalPath, outputDir);

                Progress = Progress with { Fraction = 1.0, PercentText = "100%", EtaText = "00:00", IsIndeterminate = false, StageText = $"Saved to {routeLabel}" };
                Stage = DownloadStage.Completed(finalPath);
                RecordHistoryItem(titleSnap, normalized, finalPath, preset.ShortLabel(), platformSnap, routeLabel);
                if (finalPath != null) AppendLog(LogLevel.Info, $"Saved to {routeLabel}: {finalPath}");
            }
            else
            {
                var msg = YTDLPParser.FriendlyErrorMessage(_activeDownloadLines, result.ExitCode, cookieSettings.DisplayName, result.UsedDirectFallback);
                Progress = Progress with { IsIndeterminate = false, StageText = "Failed" };
                Stage = DownloadStage.Failed(msg);
            }

            ProcessNextQueuedGrabIfNeeded();
        }
        catch (OperationCanceledException)
        {
            Stage = DownloadStage.Cancelled();
            Progress = Progress with { IsIndeterminate = false, StageText = "Cancelled" };
        }
        catch (Exception ex)
        {
            Progress = Progress with { IsIndeterminate = false, StageText = "Failed" };
            Stage = DownloadStage.Failed(ex.Message);
            AppendLog(LogLevel.Error, ex.Message);
            ProcessNextQueuedGrabIfNeeded();
        }
    }

    private void RelocateCompanionThumbnail(string? videoPath, string fallbackDir)
    {
        if (string.IsNullOrEmpty(videoPath)) return;
        try
        {
            var thumbDir = _folderRouting.ResolveThumbnailDirectory(fallbackDir);
            var baseName = Path.GetFileNameWithoutExtension(videoPath);
            var currentThumb = Path.Combine(Path.GetDirectoryName(videoPath) ?? fallbackDir, baseName + ".jpg");
            if (!File.Exists(currentThumb)) return;
            var targetThumb = Path.Combine(thumbDir, baseName + ".jpg");
            if (string.Equals(Path.GetFullPath(currentThumb), Path.GetFullPath(targetThumb), StringComparison.OrdinalIgnoreCase)) return;
            Directory.CreateDirectory(thumbDir);
            File.Move(currentThumb, targetThumb, overwrite: true);
        }
        catch { }
    }

    private async Task<(int ExitCode, bool UsedDirectFallback, bool Cancelled)> RunDownloadWithCookieFallbackAsync(
        string targetUrl,
        FormatPreset preset,
        CookieBrowser requestedBrowser,
        string requestedBrowserLabel,
        string? cookiesFilePath,
        string outputDir,
        string? referer,
        string? userAgent,
        string? pageTitleOverride,
        string ytDlpPath,
        string ffmpegLocation,
        IDictionary<string, string> env,
        CancellationToken ct)
    {
        var usedDirectFallback = false;
        var exitCode = await ExecuteDownloadPassAsync(
            targetUrl, preset, requestedBrowser, cookiesFilePath, outputDir,
            ffmpegLocation, referer, userAgent, pageTitleOverride, ytDlpPath, env, ct);

        if (ct.IsCancellationRequested || (_activeDownloadHandle?.IsCancelled == true))
        {
            MarkCancelled();
            return (exitCode, usedDirectFallback, true);
        }

        var canRetryWithoutCookies = requestedBrowser != CookieBrowser.None && requestedBrowser != CookieBrowser.CookiesFile;
        if (exitCode != 0 && canRetryWithoutCookies && YTDLPParser.IsLocalCookieAccessError(_activeDownloadLines))
        {
            AppendLog(LogLevel.Warning, $"{requestedBrowserLabel} cookies unavailable locally — retrying directly without cookies...");
            usedDirectFallback = true;
            CookieFallbackNotice = $"{requestedBrowserLabel} cookies locked/missing — ran without cookies";
            _capturedOutputPath = null;
            _activeDownloadLines.Clear();
            _streamIndex = 0;
            Progress = new DownloadProgress(0, "0%", "--", "--", "", "Retrying without cookies...", true);

            exitCode = await ExecuteDownloadPassAsync(
                targetUrl, preset, CookieBrowser.None, null, outputDir,
                ffmpegLocation, referer, userAgent, pageTitleOverride, ytDlpPath, env, ct);

            if (ct.IsCancellationRequested || (_activeDownloadHandle?.IsCancelled == true))
            {
                MarkCancelled();
                return (exitCode, usedDirectFallback, true);
            }
        }

        return (exitCode, usedDirectFallback, false);
    }

    private void MarkCancelled()
    {
        Stage = DownloadStage.Cancelled();
        Progress = Progress with { IsIndeterminate = false, StageText = "Cancelled" };
        AppendLog(LogLevel.Warning, "Download cancelled by user.");
    }

    private async Task<int> ExecuteDownloadPassAsync(
        string url,
        FormatPreset preset,
        CookieBrowser cookies,
        string? cookiesFilePath,
        string outputDirectory,
        string ffmpegLocation,
        string? referer,
        string? userAgent,
        string? pageTitleOverride,
        string ytDlpPath,
        IDictionary<string, string> env,
        CancellationToken ct)
    {
        var args = YTDLPParser.BuildDownloadArguments(
            url, preset, cookies, cookiesFilePath, outputDirectory,
            ffmpegLocation, referer, userAgent, pageTitleOverride, _customization);
        AppendLog(LogLevel.Command, "$ " + YTDLPParser.ShellCommandPreview(ytDlpPath, args));

        var handle = new ActiveProcessHandle();
        _activeDownloadHandle = handle;

        var exitCode = await ProcessRunner.RunStreamingAsync(ytDlpPath, args, env, handle, line =>
        {
            _platform.RunOnMainThread(() =>
            {
                _activeDownloadLines.Add(line);
                HandleDownloadOutputLine(line, preset);
            });
        }, ct);

        await Task.Delay(50, CancellationToken.None);
        return exitCode;
    }

    public void CancelDownload()
    {
        _activeDownloadHandle?.Cancel();
        _activeDownloadCts?.Cancel();
    }

    public void StartBrowserBridge(int port = LocalBridgeServer.DefaultPort)
    {
        _bridgeServer?.Stop();
        BridgeErrorMessage = null;

        try
        {
            var server = new LocalBridgeServer(
                port,
                () =>
                {
                    var tcs = new TaskCompletionSource<BridgeHealthResponse>();
                    _platform.RunOnMainThread(() => tcs.TrySetResult(CurrentBridgeHealth()));
                    return tcs.Task;
                },
                req =>
                {
                    var tcs = new TaskCompletionSource<BridgeGrabResponse>();
                    _platform.RunOnMainThread(() => tcs.TrySetResult(HandleIncomingBrowserGrab(req)));
                    return tcs.Task;
                });

            var bound = server.Start();
            _bridgeServer = server;
            BridgePort = bound;
            IsBridgeListening = true;
            AppendLog(LogLevel.Info, $"Browser bridge listening on 127.0.0.1:{bound}");
        }
        catch (Exception ex)
        {
            IsBridgeListening = false;
            BridgeErrorMessage = ex.Message;
            AppendLog(LogLevel.Warning, $"Browser bridge unavailable: {ex.Message}");
        }
    }

    public void StopBrowserBridge()
    {
        _bridgeServer?.Stop();
        _bridgeServer = null;
        IsBridgeListening = false;
    }

    public BridgeHealthResponse CurrentBridgeHealth() => new()
    {
        Ok = true,
        App = "IZZ Video",
        Version = "2.0.0",
        Port = BridgePort,
        Stage = Stage.Kind switch
        {
            DownloadStageKind.Idle => "idle",
            DownloadStageKind.Downloading => "downloading",
            DownloadStageKind.Completed => "completed",
            DownloadStageKind.Cancelled => "cancelled",
            DownloadStageKind.Failed => "failed",
            _ => "idle"
        },
        Percent = Progress.Fraction * 100.0,
        ActiveUrl = string.IsNullOrEmpty(UrlInput) ? null : UrlInput,
        ActiveTitle = Metadata?.Title ?? _requestPageTitle,
        SpeedText = Stage.IsActive ? Progress.SpeedText : null,
        EtaText = Stage.IsActive ? Progress.EtaText : null,
        QueueCount = DownloadQueue.Count,
        YtDlpAvailable = ToolPaths.YtDlpAvailable,
        FfmpegAvailable = ToolPaths.FfmpegAvailable,
        SupportsExtensionCookies = true
    };

    public bool HandleDeepLink(string rawUri)
    {
        var req = IZZDeepLink.Parse(rawUri);
        if (req == null) return false;

        var now = DateTimeOffset.UtcNow;
        if (_lastDeepLinkUrl == rawUri && _lastDeepLinkAt is { } lastAt && (now - lastAt).TotalSeconds < 0.6)
            return true;

        _lastDeepLinkUrl = rawUri;
        _lastDeepLinkAt = now;
        HandleIncomingBrowserGrab(req);
        return true;
    }

    public BridgeGrabResponse HandleIncomingBrowserGrab(BrowserGrabRequest request)
    {
        var normalized = YTDLPParser.NormalizedUrlString(request.Url);
        var targetPreset = request.Preset ?? SelectedPreset;

        if (!YTDLPParser.IsValidSupportedUrl(normalized))
        {
            return new BridgeGrabResponse
            {
                Ok = false,
                Accepted = false,
                Queued = false,
                QueuePosition = 0,
                Url = normalized,
                Preset = targetPreset.WireValue(),
                CookiesSynced = 0,
                Message = "Unsupported or invalid HTTP/HTTPS URL."
            };
        }

        BridgeRequestsCount++;
        var sourceLabel = request.BrowserName ?? request.Source ?? "Browser";
        var (syncedCookiePath, syncedCount) = PersistExtensionCookies(request.Cookies);

        if (AutoBringToFrontOnGrab)
        {
            _platform.ActivateMainWindow();
        }

        var safeFallbacks = (request.FallbackStreams ?? new List<string>())
            .Select(YTDLPParser.NormalizedUrlString)
            .Where(s => YTDLPParser.IsValidSupportedUrl(s) && s != normalized)
            .ToList();

        if (Stage.IsActive)
        {
            var queuedItem = new QueuedGrabRequest(
                Guid.NewGuid(), normalized, targetPreset, sourceLabel,
                syncedCookiePath, syncedCount, request.BrowserName,
                request.Referer, request.UserAgent, request.PageTitle, safeFallbacks);
            DownloadQueue.Add(queuedItem);
            var position = DownloadQueue.Count;
            AppendLog(LogLevel.Info, $"Queued (#{position}) from {sourceLabel} [{targetPreset.ShortLabel()}]: {normalized}");
            return new BridgeGrabResponse
            {
                Ok = true,
                Accepted = true,
                Queued = true,
                QueuePosition = position,
                Url = normalized,
                Preset = targetPreset.WireValue(),
                CookiesSynced = syncedCount,
                Message = $"Queued in IZZ Video (#{position})."
            };
        }

        ApplyIncomingRequest(
            normalized, targetPreset, syncedCookiePath, syncedCount,
            request.BrowserName, sourceLabel, request.Referer, request.UserAgent,
            request.PageTitle, safeFallbacks, request.AutoStart ?? true);

        return new BridgeGrabResponse
        {
            Ok = true,
            Accepted = true,
            Queued = false,
            QueuePosition = 0,
            Url = normalized,
            Preset = targetPreset.WireValue(),
            CookiesSynced = syncedCount,
            Message = (request.AutoStart ?? true) ? "Downloading in IZZ Video tray." : "Preview loaded in IZZ Video."
        };
    }

    public void RemoveQueuedItem(Guid id)
    {
        var item = DownloadQueue.FirstOrDefault(x => x.Id == id);
        if (item != null) DownloadQueue.Remove(item);
    }

    public void ClearQueue() => DownloadQueue.Clear();

    public void StartNextQueuedItemNow()
    {
        if (!Stage.IsActive) ProcessNextQueuedGrabIfNeeded();
    }

    public void RevealHistoryItem(DownloadHistoryItem item)
    {
        if (!string.IsNullOrEmpty(item.OutputPath) && File.Exists(item.OutputPath))
        {
            _platform.OpenFolderOrRevealFile(Path.GetDirectoryName(item.OutputPath) ?? ActiveOutputFolderPath, item.OutputPath);
        }
        else
        {
            UrlInput = item.Url;
            _ = FetchInfoAsync(force: true);
        }
    }

    public void ClearHistory()
    {
        DownloadHistory.Clear();
        SaveHistory();
    }

    public async Task RefreshYtDlpVersionAsync()
    {
        if (!ToolPaths.YtDlpAvailable) return;
        try
        {
            var env = YTDLPParser.BuildEnvironment(additionalBinDirectory: ToolPaths.BundledBinDirectory);
            var res = await ProcessRunner.runBufferedAsync(ToolPaths.YtDlpPath, new[] { "--version" }, env).ConfigureAwait(false);
            var ver = Encoding.UTF8.GetString(res.StdoutData).Trim();
            if (!string.IsNullOrEmpty(ver))
                _platform.RunOnMainThread(() => YtDlpVersionText = ver);
        }
        catch { }
    }

    public async Task UpdateYtDlpEngineAsync()
    {
        if (!ToolPaths.YtDlpAvailable || IsUpdatingYtDlp) return;
        _platform.RunOnMainThread(() => IsUpdatingYtDlp = true);
        try
        {
            var env = YTDLPParser.BuildEnvironment(additionalBinDirectory: ToolPaths.BundledBinDirectory);
            var res = await ProcessRunner.runBufferedAsync(ToolPaths.YtDlpPath, new[] { "-U" }, env).ConfigureAwait(false);
            var msg = Encoding.UTF8.GetString(res.StdoutData).Trim();
            if (!string.IsNullOrEmpty(msg))
                _platform.RunOnMainThread(() => AppendLog(LogLevel.Info, msg));
            await RefreshYtDlpVersionAsync().ConfigureAwait(false);
        }
        catch { }
        finally
        {
            _platform.RunOnMainThread(() => IsUpdatingYtDlp = false);
        }
    }

    private void ApplyIncomingRequest(
        string url,
        FormatPreset preset,
        string? cookiePath,
        int cookieCount,
        string? browserName,
        string sourceLabel,
        string? referer,
        string? userAgent,
        string? pageTitle,
        List<string> fallbackStreams,
        bool autoStart)
    {
        _autoFetchCts?.Cancel();
        _activeFetchHandle?.Cancel();
        _activeFetchCts?.Cancel();
        _thumbnailCts?.Cancel();

        _isApplyingExtensionState = true;
        try
        {
            if (_urlInput != url)
            {
                Metadata = null;
                ThumbnailBytes = null;
            }
            UrlInput = url;
            SelectedPreset = preset;
            _requestReferer = YTDLPParser.SanitizeHeaderValue(referer);
            _requestUserAgent = YTDLPParser.SanitizeHeaderValue(userAgent);
            _requestPageTitle = pageTitle;
            _requestFallbackStreams = fallbackStreams;
            FetchErrorMessage = null;
            CookieFallbackNotice = null;
            _lastFetchedKey = null;

            if (cookiePath != null)
            {
                ExtensionCookiesPath = cookiePath;
                var label = browserName ?? "Browser Extension";
                ExtensionCookiesSummary = $"{label} ({cookieCount} cookies)";
                AppendLog(LogLevel.Info, $"Synced {cookieCount} cookies from {label}.");
            }
            else
            {
                ExtensionCookiesPath = null;
                ExtensionCookiesSummary = null;
            }
        }
        finally
        {
            _isApplyingExtensionState = false;
        }

        AppendLog(LogLevel.Info, $"Connected from {sourceLabel} [{preset.ShortLabel()}]: {url}");
        if (autoStart) _ = StartDownloadAsync();
        else _ = FetchInfoAsync(force: true);
    }

    private void ProcessNextQueuedGrabIfNeeded()
    {
        if (Stage.IsActive || DownloadQueue.Count == 0) return;
        var next = DownloadQueue[0];
        DownloadQueue.RemoveAt(0);
        ApplyIncomingRequest(
            next.Url, next.Preset, next.ExtensionCookiesPath, next.ExtensionCookieCount,
            next.ExtensionBrowserName, next.SourceLabel, next.Referer, next.UserAgent,
            next.PageTitle, next.FallbackStreams?.ToList() ?? new List<string>(), true);
    }

    private (string? Path, int Count) PersistExtensionCookies(List<BrowserCookieItem>? cookies)
    {
        if (cookies == null || cookies.Count == 0) return (null, 0);
        var dir = AppDataDirectory();
        var filePath = Path.Combine(dir, $"extension-cookies-{Guid.NewGuid():N}"[..26] + ".txt");
        CleanupOldExtensionCookieFiles(dir);
        try
        {
            var count = NetscapeCookieWriter.Write(cookies, filePath);
            return count > 0 ? (filePath, count) : (null, 0);
        }
        catch (Exception ex)
        {
            AppendLog(LogLevel.Warning, $"Could not save synced extension cookies: {ex.Message}");
            return (null, 0);
        }
    }

    private void CleanupOldExtensionCookieFiles(string dir)
    {
        try
        {
            if (!Directory.Exists(dir)) return;
            var cutoff = DateTime.UtcNow.AddHours(-1);
            foreach (var file in Directory.EnumerateFiles(dir, "extension-cookies-*.txt"))
            {
                if (string.Equals(file, ExtensionCookiesPath, StringComparison.OrdinalIgnoreCase)) continue;
                if (File.GetLastWriteTimeUtc(file) < cutoff)
                {
                    try { File.Delete(file); } catch { }
                }
            }
        }
        catch { }
    }

    public string? InstallAndRevealBrowserExtension()
    {
        var sourceDir = BundledBrowserExtensionDirectory();
        if (sourceDir == null)
        {
            AppendLog(LogLevel.Warning, "Bundled browser extension files were not found.");
            return null;
        }

        var targetDir = InstalledExtensionDirectory();
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(targetDir)!);
            if (Directory.Exists(targetDir)) Directory.Delete(targetDir, recursive: true);
            CopyDirectoryRecursive(sourceDir, targetDir);

            _platform.SetClipboardText(targetDir);
            _platform.OpenFolderOrRevealFile(Path.GetDirectoryName(targetDir)!, targetDir);
            AppendLog(LogLevel.Info, $"Prepared browser extension folder at {targetDir}");
            return targetDir;
        }
        catch (Exception ex)
        {
            AppendLog(LogLevel.Error, $"Failed to prepare extension folder: {ex.Message}");
            return null;
        }
    }

    public void CopyBookmarkletToClipboard()
    {
        const string snippet = "javascript:(function(){location.href='izzvideo://grab?url='+encodeURIComponent(location.href)+'&autostart=1&source=bookmarklet';})();";
        _platform.SetClipboardText(snippet);
        AppendLog(LogLevel.Info, "Copied universal IZZ Video bookmarklet to clipboard.");
    }

    public void ClearLogs() => Logs.Clear();

    public void CopyLogsToClipboard()
    {
        var text = string.Join("\n", Logs.Select(l => $"[{l.Timestamp:HH:mm:ss}] {l.Message}"));
        _platform.SetClipboardText(text);
    }

    private static void CopyDirectoryRecursive(string sourceDir, string targetDir)
    {
        Directory.CreateDirectory(targetDir);
        foreach (var file in Directory.GetFiles(sourceDir))
            File.Copy(file, Path.Combine(targetDir, Path.GetFileName(file)), overwrite: true);
        foreach (var subDir in Directory.GetDirectories(sourceDir))
            CopyDirectoryRecursive(subDir, Path.Combine(targetDir, Path.GetFileName(subDir)));
    }

    private void HandleDownloadOutputLine(string rawLine, FormatPreset preset)
    {
        var ev = YTDLPParser.ParseLine(rawLine);
        switch (ev.Kind)
        {
            case ParsedLineEventKind.OutputFilePath:
                _capturedOutputPath = ev.Path;
                break;

            case ParsedLineEventKind.StreamDestination:
                _streamIndex++;
                _capturedOutputPath = ev.Path;
                if (preset.IsAudioOnly() || ev.IsAudioHint)
                    _currentStreamLabel = _streamIndex > 1 ? "Downloading Audio (2/2)..." : "Downloading Audio...";
                else
                    _currentStreamLabel = _streamIndex == 1 ? "Downloading Video (1/2)..." : "Downloading Audio (2/2)...";
                Progress = Progress with { StageText = _currentStreamLabel };
                AppendLog(LogLevel.Info, rawLine);
                break;

            case ParsedLineEventKind.Progress:
                var clamped = Math.Clamp(ev.Percent, 0, 100);
                var pctText = clamped >= 100 ? "100%" : $"{clamped:0.0}%";
                Progress = Progress with
                {
                    Fraction = clamped / 100.0,
                    PercentText = pctText,
                    SpeedText = ev.Speed ?? Progress.SpeedText,
                    EtaText = ev.Eta ?? Progress.EtaText,
                    SizeText = ev.Size ?? Progress.SizeText,
                    IsIndeterminate = false,
                    StageText = _currentStreamLabel
                };
                if (Logs.Count > 0 && Logs[^1].Level == LogLevel.Progress)
                    Logs[^1] = LogEntry.Create(LogLevel.Progress, rawLine);
                else
                    AppendLog(LogLevel.Progress, rawLine);
                break;

            case ParsedLineEventKind.PostProcess:
                if (!string.IsNullOrEmpty(ev.Path)) _capturedOutputPath = ev.Path;
                Progress = Progress with { Fraction = 0.99, PercentText = "99%", SpeedText = "--", EtaText = "00:01", IsIndeterminate = true, StageText = ev.StageLabel ?? "Processing..." };
                AppendLog(LogLevel.Info, rawLine);
                break;

            case ParsedLineEventKind.AlreadyDownloaded:
                _capturedOutputPath = ev.Path;
                Progress = Progress with { Fraction = 1.0, PercentText = "100%", IsIndeterminate = false, StageText = "Already downloaded" };
                AppendLog(LogLevel.Info, rawLine);
                break;

            case ParsedLineEventKind.Log:
                AppendLog(ev.Level, ev.Text ?? rawLine);
                break;
        }
    }

    private void RecordHistoryItem(string title, string url, string? outputPath, string presetLabel, string platform, string routingLabel)
    {
        DownloadHistory.Insert(0, new DownloadHistoryItem(
            Guid.NewGuid(), title, url, outputPath, presetLabel, platform, routingLabel, DateTimeOffset.Now));
        while (DownloadHistory.Count > 50) DownloadHistory.RemoveAt(DownloadHistory.Count - 1);
        SaveHistory();
    }

    private void LoadHistory()
    {
        try
        {
            if (File.Exists(_historyFilePath))
            {
                var items = JsonSerializer.Deserialize<List<DownloadHistoryItem>>(File.ReadAllText(_historyFilePath));
                if (items != null)
                {
                    foreach (var it in items) DownloadHistory.Add(it);
                }
            }
        }
        catch { }
    }

    private void SaveHistory()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_historyFilePath)!);
            File.WriteAllText(_historyFilePath, JsonSerializer.Serialize(DownloadHistory.ToList()));
        }
        catch { }
    }

    private void UpdateClipboardMonitorState()
    {
        _clipboardMonitorCts?.Cancel();
        if (!AutoMonitorClipboard) return;

        _lastSeenClipboard = _platform.GetClipboardText()?.Trim();
        var cts = new CancellationTokenSource();
        _clipboardMonitorCts = cts;
        _ = Task.Run(async () =>
        {
            while (!cts.Token.IsCancellationRequested)
            {
                try { await Task.Delay(900, cts.Token).ConfigureAwait(false); }
                catch { break; }

                _platform.RunOnMainThread(() =>
                {
                    if (Stage.IsActive) return;
                    var clip = _platform.GetClipboardText()?.Trim();
                    if (!string.IsNullOrEmpty(clip) && clip != _lastSeenClipboard)
                    {
                        _lastSeenClipboard = clip;
                        if (clip != UrlInput && YTDLPParser.IsValidSupportedUrl(clip) && LooksLikeMediaHost(clip))
                        {
                            UrlInput = clip;
                            _ = FetchInfoAsync(force: true);
                        }
                    }
                });
            }
        }, cts.Token);
    }

    private static bool LooksLikeMediaHost(string url)
    {
        var l = url.ToLowerInvariant();
        return l.Contains("youtube.com") || l.Contains("youtu.be") || l.Contains("instagram.com")
            || l.Contains("tiktok.com") || l.Contains("facebook.com") || l.Contains("fb.watch")
            || l.Contains("x.com") || l.Contains("twitter.com") || l.Contains("vimeo.com")
            || l.Contains(".m3u8") || l.Contains(".mp4");
    }

    private static List<string> ParseLines(byte[] data) =>
        Encoding.UTF8.GetString(data)
            .Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries)
            .Select(l => l.Trim())
            .Where(l => !string.IsNullOrEmpty(l))
            .ToList();

    private void LogStderrLines(List<string> lines)
    {
        foreach (var line in lines)
        {
            var lvl = line.Contains("ERROR:", StringComparison.Ordinal) ? LogLevel.Error
                : line.Contains("WARNING:", StringComparison.Ordinal) ? LogLevel.Warning
                : LogLevel.Info;
            AppendLog(lvl, line);
        }
    }

    private void AppendLog(LogLevel level, string message)
    {
        while (Logs.Count >= 500) Logs.RemoveAt(0);
        Logs.Add(LogEntry.Create(level, message));
    }

    private async Task LoadThumbnailAsync(string? url)
    {
        _thumbnailCts?.Cancel();
        ThumbnailBytes = null;
        if (string.IsNullOrEmpty(url)) return;

        var cts = new CancellationTokenSource();
        _thumbnailCts = cts;
        try
        {
            using var resp = await ThumbnailHttpClient.GetAsync(url, cts.Token).ConfigureAwait(false);
            if (!resp.IsSuccessStatusCode) return;
            var bytes = await resp.Content.ReadAsByteArrayAsync(cts.Token).ConfigureAwait(false);
            if (!cts.IsCancellationRequested && bytes.Length > 0)
            {
                _platform.RunOnMainThread(() => ThumbnailBytes = bytes);
            }
        }
        catch { }
    }

    private static AppSettingsData LoadSettings(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                var json = File.ReadAllText(path);
                return JsonSerializer.Deserialize<AppSettingsData>(json) ?? new AppSettingsData();
            }
        }
        catch { }
        return new AppSettingsData();
    }

    private void SaveSettings()
    {
        try
        {
            var dir = Path.GetDirectoryName(_settingsFilePath);
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            File.WriteAllText(_settingsFilePath, JsonSerializer.Serialize(_settings, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch { }
    }

    private bool SetField<T>(ref T field, T value, [CallerMemberName] string? prop = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return false;
        field = value;
        OnPropertyChanged(prop);
        return true;
    }

    private void OnPropertyChanged([CallerMemberName] string? prop = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(prop));

    public void Dispose()
    {
        _autoFetchCts?.Cancel();
        _activeFetchCts?.Cancel();
        _activeDownloadCts?.Cancel();
        _thumbnailCts?.Cancel();
        _clipboardMonitorCts?.Cancel();
        StopBrowserBridge();
    }
}
