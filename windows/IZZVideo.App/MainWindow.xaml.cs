using System.ComponentModel;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media.Imaging;
using IZZVideo.Core.Models;
using IZZVideo.Core.Services;
using WpfBrush = System.Windows.Media.Brush;
using WpfColor = System.Windows.Media.Color;
using WpfSolidBrush = System.Windows.Media.SolidColorBrush;

namespace IZZVideo.App;

public partial class MainWindow : Window
{
    private readonly YTDLPService _service;
    private readonly Action _onRequestMinimizeToTray;
    private readonly Action _onRequestQuit;
    private bool _isUpdatingUiFromService;
    private bool _proToolsExpanded;
    private bool _showingLogsTab;

    private static readonly CookieBrowser[] ComboBrowsers =
    {
        CookieBrowser.Chrome,
        CookieBrowser.Edge,
        CookieBrowser.Brave,
        CookieBrowser.Firefox,
        CookieBrowser.CookiesFile,
        CookieBrowser.None
    };

    private static readonly FormatPreset[] AllPresets = Enum.GetValues<FormatPreset>();
    private static readonly SponsorBlockMode[] SponsorModes = Enum.GetValues<SponsorBlockMode>();
    private static readonly SubtitleMode[] SubtitleModes = Enum.GetValues<SubtitleMode>();
    private static readonly int[] StreamCounts = { 1, 2, 4, 8, 12, 16 };

    public MainWindow(YTDLPService service, Action onRequestMinimizeToTray, Action onRequestQuit)
    {
        InitializeComponent();
        _service = service;
        _onRequestMinimizeToTray = onRequestMinimizeToTray;
        _onRequestQuit = onRequestQuit;

        _isUpdatingUiFromService = true;
        CookiesComboBox.ItemsSource = ComboBrowsers.Select(b => b.DisplayName()).ToList();
        AllFormatsComboBox.ItemsSource = AllPresets.Select(p => p.Title()).ToList();
        SponsorBlockCombo.ItemsSource = SponsorModes.Select(m => m.DisplayName()).ToList();
        SubtitlesCombo.ItemsSource = SubtitleModes.Select(m => m.DisplayName()).ToList();
        StreamsCountCombo.ItemsSource = StreamCounts.Select(n => $"{n}x").ToList();
        _isUpdatingUiFromService = false;

        QueueItemsControl.ItemsSource = _service.DownloadQueue;
        LogItemsControl.ItemsSource = _service.Logs;
        HistoryItemsControl.ItemsSource = _service.DownloadHistory;

        _service.PropertyChanged += OnServicePropertyChanged;
        _service.Logs.CollectionChanged += (_, _) => SyncLogsUi();
        _service.DownloadQueue.CollectionChanged += (_, _) => SyncQueueUi();
        _service.DownloadHistory.CollectionChanged += (_, _) => SyncLogsUi();

        SyncAllUi();
    }

    protected override void OnClosing(CancelEventArgs e)
    {
        if (System.Windows.Application.Current is App app && app.IsExiting)
        {
            base.OnClosing(e);
            return;
        }

        if (_service.KeepRunningInTray || _service.RunMode == AppRunMode.TrayOnly)
        {
            e.Cancel = true;
            _onRequestMinimizeToTray();
        }
        else
        {
            e.Cancel = true;
            _onRequestQuit();
        }
    }

    public void OpenBrowserIntegrationDialog()
    {
        var sheet = new BrowserIntegrationWindow(_service) { Owner = this };
        sheet.ShowDialog();
    }

    public void OpenFolderRoutingDialog()
    {
        var sheet = new FolderRoutingWindow(_service) { Owner = this };
        sheet.ShowDialog();
        SyncAllUi();
    }

    private void OnServicePropertyChanged(object? sender, PropertyChangedEventArgs e) => SyncAllUi();

    private void SyncAllUi()
    {
        _isUpdatingUiFromService = true;
        try
        {
            var tp = _service.ToolPaths;
            ThemeLabelText.Text = _service.ThemeMode switch
            {
                AppThemeMode.SignalGlass => "Signal Glass",
                AppThemeMode.AppleGlass => "Apple Glass",
                _ => "OLED Black"
            };
            RunModeLabelText.Text = _service.RunMode.DisplayName();
            ApplyThemeColors();

            var green = (WpfBrush)FindResource("SuccessGreen");
            var warn = (WpfBrush)FindResource("WarningAmber");
            var err = (WpfBrush)FindResource("ErrorRed");

            BridgeDot.Fill = _service.IsBridgeListening ? green : warn;
            YtDlpDot.Fill = tp.YtDlpAvailable ? green : err;
            FfmpegDot.Fill = (tp.FfmpegAvailable && tp.FfprobeAvailable) ? green : err;

            if (!tp.YtDlpAvailable || !tp.FfmpegAvailable)
            {
                var missing = new List<string>();
                if (!tp.YtDlpAvailable) missing.Add("yt-dlp.exe");
                if (!tp.FfmpegAvailable) missing.Add("ffmpeg.exe");
                MissingToolsText.Text = $"Missing bundled executable: {string.Join(", ", missing)}. Ensure Vendor binaries are beside IZZVideo.exe.";
                MissingToolsBanner.Visibility = Visibility.Visible;
            }
            else
            {
                MissingToolsBanner.Visibility = Visibility.Collapsed;
            }

            if (UrlTextBox.Text != _service.UrlInput)
                UrlTextBox.Text = _service.UrlInput;

            UrlPlaceholder.Visibility = string.IsNullOrEmpty(_service.UrlInput) ? Visibility.Visible : Visibility.Collapsed;
            ClearUrlBtn.Visibility = (!string.IsNullOrEmpty(_service.UrlInput) && !_service.Stage.IsActive) ? Visibility.Visible : Visibility.Collapsed;
            UrlTextBox.IsEnabled = !_service.Stage.IsActive;
            PasteBtn.IsEnabled = !_service.Stage.IsActive;
            ClipboardWatchCheckBox.IsChecked = _service.AutoMonitorClipboard;

            FetchBtn.IsEnabled = _service.CanFetchInfo;
            FetchBtnText.Text = _service.IsFetchingInfo ? "Fetching..." : "Preview";

            PreviewLoadingCard.Visibility = (_service.IsFetchingInfo && _service.Metadata == null && _service.FetchErrorMessage == null)
                ? Visibility.Visible
                : Visibility.Collapsed;

            var route = _service.ResolvedDestination;

            if (_service.FetchErrorMessage != null)
            {
                FetchErrorText.Text = _service.FetchErrorMessage;
                FetchUseCookiesBtn.Visibility = _service.FetchErrorMessage.Contains("cookies.txt", StringComparison.OrdinalIgnoreCase)
                    ? Visibility.Visible
                    : Visibility.Collapsed;
                FetchErrorCard.Visibility = Visibility.Visible;
                PreviewMetaCard.Visibility = Visibility.Collapsed;
            }
            else if (_service.Metadata is { } meta)
            {
                FetchErrorCard.Visibility = Visibility.Collapsed;
                PreviewMetaCard.Visibility = Visibility.Visible;
                PlatformText.Text = meta.Platform;
                DurationText.Text = meta.DurationDisplay;
                VideoTitleText.Text = meta.Title;
                UploaderText.Text = meta.Uploader ?? "";
                PreviewRouteText.Text = $"Route: {route.Category.ShortTag()} → {YTDLPService.AbbreviatedPath(route.Path)}";
                ThumbDownloadBtn.IsEnabled = _service.CanDownloadThumbnail;
                ThumbBtnLabel.Text = _service.ThumbnailStatusMessage ?? "Thumb JPG";

                if (!string.IsNullOrEmpty(meta.ResolutionLabel))
                {
                    ResolutionText.Text = meta.ResolutionLabel;
                    ResolutionBadge.Visibility = Visibility.Visible;
                }
                else
                {
                    ResolutionBadge.Visibility = Visibility.Collapsed;
                }

                if (!string.IsNullOrEmpty(meta.VideoCodec))
                {
                    CodecText.Text = meta.Fps is >= 48 ? $"{meta.VideoCodec} • {Math.Round(meta.Fps.Value)}fps" : meta.VideoCodec;
                    CodecBadge.Visibility = Visibility.Visible;
                }
                else
                {
                    CodecBadge.Visibility = Visibility.Collapsed;
                }

                if (!string.IsNullOrEmpty(meta.EstimatedFilesizeText))
                {
                    EstimatedSizeText.Text = $"~{meta.EstimatedFilesizeText}";
                    SizeBadge.Visibility = Visibility.Visible;
                }
                else
                {
                    SizeBadge.Visibility = Visibility.Collapsed;
                }

                LoadThumbnailControl(_service.ThumbnailBytes);
            }
            else
            {
                FetchErrorCard.Visibility = Visibility.Collapsed;
                PreviewMetaCard.Visibility = Visibility.Collapsed;
            }

            // Presets
            var pIdx = Array.IndexOf(AllPresets, _service.SelectedPreset);
            if (pIdx >= 0 && AllFormatsComboBox.SelectedIndex != pIdx)
                AllFormatsComboBox.SelectedIndex = pIdx;
            AllFormatsComboBox.IsEnabled = !_service.Stage.IsActive;
            UpdatePresetHighlight();

            // Cookies & Active Routed Output Folder
            var cIdx = Array.IndexOf(ComboBrowsers, _service.CookieBrowser);
            if (cIdx >= 0 && CookiesComboBox.SelectedIndex != cIdx)
                CookiesComboBox.SelectedIndex = cIdx;
            CookiesComboBox.IsEnabled = !_service.Stage.IsActive;
            CookieHelperTextBlock.Text = _service.ExtensionCookiesSummary is { } extSummary
                ? $"Synced live cookies: {extSummary}"
                : (_service.CookieFallbackNotice ?? _service.CookieHelperText);

            ActiveRouteLabel.Text = $"DESTINATION ({route.Category.ShortTag().ToUpperInvariant()})";
            OutputFolderText.Text = _service.DisplayOutputFolder;

            // Creator Pro Tools
            var cust = _service.Customization;
            TrimCheckBox.IsChecked = cust.TrimEnabled;
            if (TrimStartBox.Text != cust.TrimStart) TrimStartBox.Text = cust.TrimStart;
            if (TrimEndBox.Text != cust.TrimEnd) TrimEndBox.Text = cust.TrimEnd;
            ExactCutCheckBox.IsChecked = cust.ForceKeyframeCut;
            TrimStartBox.IsEnabled = cust.TrimEnabled && !_service.Stage.IsActive;
            TrimEndBox.IsEnabled = cust.TrimEnabled && !_service.Stage.IsActive;
            ExactCutCheckBox.IsEnabled = cust.TrimEnabled && !_service.Stage.IsActive;

            var sbIdx = Array.IndexOf(SponsorModes, cust.SponsorBlock);
            if (sbIdx >= 0 && SponsorBlockCombo.SelectedIndex != sbIdx) SponsorBlockCombo.SelectedIndex = sbIdx;
            var subIdx = Array.IndexOf(SubtitleModes, cust.Subtitles);
            if (subIdx >= 0 && SubtitlesCombo.SelectedIndex != subIdx) SubtitlesCombo.SelectedIndex = subIdx;

            ChaptersCheckBox.IsChecked = cust.EmbedChapters;
            MetadataCheckBox.IsChecked = cust.EmbedMetadata;
            SaveThumbCheckBox.IsChecked = cust.AlsoSaveThumbnail;

            var sIdx = Array.IndexOf(StreamCounts, cust.ConcurrentFragments);
            if (sIdx < 0) sIdx = 2; // default 4x
            if (StreamsCountCombo.SelectedIndex != sIdx) StreamsCountCombo.SelectedIndex = sIdx;

            UpdateEngineBtn.Content = _service.IsUpdatingYtDlp
                ? "Updating..."
                : (_service.YtDlpVersionText != null ? $"yt-dlp {_service.YtDlpVersionText}" : "Update yt-dlp");
            UpdateEngineBtn.IsEnabled = !_service.IsUpdatingYtDlp;

            // Progress / Result / Download CTA
            var st = _service.Stage;
            ProgressCardBorder.Visibility = st.Kind == DownloadStageKind.Downloading ? Visibility.Visible : Visibility.Collapsed;
            CompletedBanner.Visibility = st.Kind == DownloadStageKind.Completed ? Visibility.Visible : Visibility.Collapsed;
            FailedBanner.Visibility = st.Kind == DownloadStageKind.Failed ? Visibility.Visible : Visibility.Collapsed;
            PrimaryDownloadBtn.Visibility = st.IsActive ? Visibility.Collapsed : Visibility.Visible;
            PrimaryDownloadBtn.IsEnabled = _service.CanStartDownload;
            PrimaryDownloadLabel.Text = _service.DownloadButtonTitle;
            PrimaryDownloadBadge.Text = $" • {_service.DownloadButtonBadge}";

            if (st.Kind == DownloadStageKind.Downloading)
            {
                StageTextBlock.Text = _service.Progress.StageText;
                PercentTextBlock.Text = _service.Progress.PercentText;
                DownloadProgressBar.IsIndeterminate = _service.Progress.IsIndeterminate;
                DownloadProgressBar.Value = Math.Clamp(_service.Progress.Fraction * 100.0, 0, 100);
                SpeedTextBlock.Text = $"SPEED: {_service.Progress.SpeedText}";
                EtaTextBlock.Text = $"ETA: {_service.Progress.EtaText}";
                SizeTextBlock.Text = string.IsNullOrEmpty(_service.Progress.SizeText) ? "" : $"SIZE: {_service.Progress.SizeText}";
            }
            else if (st.Kind == DownloadStageKind.Completed)
            {
                CompletedFileText.Text = !string.IsNullOrEmpty(st.OutputPath)
                    ? Path.GetFileName(st.OutputPath)
                    : _service.DisplayOutputFolder;
            }
            else if (st.Kind == DownloadStageKind.Failed)
            {
                FailedErrorText.Text = st.ErrorMessage ?? "Download failed.";
                FailedUseCookiesBtn.Visibility = (st.ErrorMessage?.Contains("cookies.txt", StringComparison.OrdinalIgnoreCase) == true)
                    ? Visibility.Visible
                    : Visibility.Collapsed;
            }

            SyncQueueUi();
            SyncLogsUi();
        }
        finally
        {
            _isUpdatingUiFromService = false;
        }
    }

    private void ApplyThemeColors()
    {
        var bgColor = _service.ThemeMode switch
        {
            AppThemeMode.AppleGlass => WpfColor.FromArgb(0xCC, 0x16, 0x16, 0x1A),
            AppThemeMode.OledBlack => WpfColor.FromArgb(0xFF, 0x00, 0x00, 0x00),
            _ => WpfColor.FromArgb(0xEB, 0x06, 0x06, 0x07)
        };
        RootBackdropBorder.Background = new WpfSolidBrush(bgColor);
    }

    private void LoadThumbnailControl(byte[]? bytes)
    {
        if (bytes is { Length: > 0 })
        {
            try
            {
                var bmp = new BitmapImage();
                using var ms = new MemoryStream(bytes);
                bmp.BeginInit();
                bmp.CacheOption = BitmapCacheOption.OnLoad;
                bmp.StreamSource = ms;
                bmp.EndInit();
                bmp.Freeze();
                ThumbnailImageControl.Source = bmp;
                return;
            }
            catch { }
        }
        ThumbnailImageControl.Source = null;
    }

    private void UpdatePresetHighlight()
    {
        var activeBg = (WpfBrush)FindResource("AccentSignalSoft");
        var activeBorder = (WpfBrush)FindResource("AccentSignal");
        var normalBg = (WpfBrush)FindResource("BgInput");
        var normalBorder = (WpfBrush)FindResource("BorderSubtle");

        var buttons = new[] { PresetBestMp4Btn, Preset1080pBtn, PresetMax4KBtn, PresetProResBtn, PresetWavBtn, PresetMp3Btn };
        foreach (var btn in buttons)
        {
            var isSelected = btn.Tag is string tag && tag == _service.SelectedPreset.WireValue();
            btn.Background = isSelected ? activeBg : normalBg;
            btn.BorderBrush = isSelected ? activeBorder : normalBorder;
            btn.IsEnabled = !_service.Stage.IsActive;
        }
    }

    private void SyncQueueUi()
    {
        QueuePanelBorder.Visibility = _service.DownloadQueue.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        QueueHeadingText.Text = $"QUEUED ({_service.DownloadQueue.Count})";
        DownloadNextBtn.Visibility = !_service.Stage.IsActive ? Visibility.Visible : Visibility.Collapsed;
    }

    private void SyncLogsUi()
    {
        LogCountText.Text = _service.DownloadHistory.Count > 0
            ? $"{_service.DownloadHistory.Count} saved"
            : _service.Logs.Count.ToString();
        LogBodyBorder.Visibility = _service.IsLogDrawerOpen ? Visibility.Visible : Visibility.Collapsed;
        LogActionsPanel.Visibility = _service.IsLogDrawerOpen ? Visibility.Visible : Visibility.Collapsed;
        LogChevronText.Text = _service.IsLogDrawerOpen ? "▾" : "▸";

        HistoryScrollViewer.Visibility = _showingLogsTab ? Visibility.Collapsed : Visibility.Visible;
        LogScrollViewer.Visibility = _showingLogsTab ? Visibility.Visible : Visibility.Collapsed;

        if (_service.IsLogDrawerOpen && _showingLogsTab)
            LogScrollViewer.ScrollToEnd();
    }

    private void OnUrlTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        _service.UrlInput = UrlTextBox.Text;
    }

    private void OnUrlKeyDown(object sender, System.Windows.Input.KeyEventArgs e)
    {
        if (e.Key == Key.Enter && _service.CanFetchInfo)
            _ = _service.FetchInfoAsync(force: true);
    }

    private void OnClipboardWatchChanged(object sender, RoutedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        _service.AutoMonitorClipboard = ClipboardWatchCheckBox.IsChecked == true;
    }

    private void OnCycleRunModeClick(object sender, RoutedEventArgs e)
    {
        _service.RunMode = _service.RunMode == AppRunMode.WindowAndTray
            ? AppRunMode.TrayOnly
            : AppRunMode.WindowAndTray;
    }

    private void OnCycleThemeClick(object sender, RoutedEventArgs e)
    {
        _service.ThemeMode = _service.ThemeMode switch
        {
            AppThemeMode.SignalGlass => AppThemeMode.AppleGlass,
            AppThemeMode.AppleGlass => AppThemeMode.OledBlack,
            _ => AppThemeMode.SignalGlass
        };
    }

    private void OnClearUrlClick(object sender, RoutedEventArgs e) => _service.ClearUrl();
    private void OnPasteClick(object sender, RoutedEventArgs e) => _service.PasteFromClipboardAndFetch();
    private void OnFetchClick(object sender, RoutedEventArgs e) => _ = _service.FetchInfoAsync(force: true);
    private void OnDownloadThumbnailClick(object sender, RoutedEventArgs e) => _ = _service.DownloadCurrentThumbnailAsync(revealAfterSave: true);
    private void OnStartDownloadClick(object sender, RoutedEventArgs e) => _ = _service.StartDownloadAsync();
    private void OnCancelClick(object sender, RoutedEventArgs e) => _service.CancelDownload();
    private void OnBrowseActiveRouteClick(object sender, RoutedEventArgs e)
    {
        var route = _service.ResolvedDestination;
        _service.ChooseFolderForCategory(route.Category);
    }
    private void OnOpenFolderClick(object sender, RoutedEventArgs e) => _service.OpenOutputFolder();
    private void OnFolderRoutingClick(object sender, RoutedEventArgs e) => OpenFolderRoutingDialog();
    private void OnUseCookiesFileClick(object sender, RoutedEventArgs e) => _service.ChooseCookiesFile();
    private void OnDownloadNextClick(object sender, RoutedEventArgs e) => _service.StartNextQueuedItemNow();
    private void OnClearQueueClick(object sender, RoutedEventArgs e) => _service.ClearQueue();
    private void OnToggleLogsClick(object sender, RoutedEventArgs e) { _service.IsLogDrawerOpen = !_service.IsLogDrawerOpen; SyncLogsUi(); }
    private void OnShowHistoryTabClick(object sender, RoutedEventArgs e) { _showingLogsTab = false; SyncLogsUi(); }
    private void OnShowLogsTabClick(object sender, RoutedEventArgs e) { _showingLogsTab = true; SyncLogsUi(); }
    private void OnViewLogsClick(object sender, RoutedEventArgs e) { _service.IsLogDrawerOpen = true; _showingLogsTab = true; SyncLogsUi(); }
    private void OnCopyLogsClick(object sender, RoutedEventArgs e) => _service.CopyLogsToClipboard();
    private void OnClearLogsClick(object sender, RoutedEventArgs e)
    {
        if (_showingLogsTab) _service.ClearLogs();
        else _service.ClearHistory();
    }
    private void OnRevealHistoryClick(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement el && el.Tag is DownloadHistoryItem item)
            _service.RevealHistoryItem(item);
    }
    private void OnCreatorInstagramClick(object sender, RoutedEventArgs e) => _service.OpenCreatorInstagram();
    private void OnBrowserIntegrationClick(object sender, RoutedEventArgs e) => OpenBrowserIntegrationDialog();
    private void OnUpdateYtDlpClick(object sender, RoutedEventArgs e) => _ = _service.UpdateYtDlpEngineAsync();
    private void OnMinimizeClick(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    private void OnCloseClick(object sender, RoutedEventArgs e) => Close();

    private void OnToggleProToolsClick(object sender, RoutedEventArgs e)
    {
        _proToolsExpanded = !_proToolsExpanded;
        ProToolsBody.Visibility = _proToolsExpanded ? Visibility.Visible : Visibility.Collapsed;
        ProToolsChevron.Text = _proToolsExpanded ? "▾" : "▸";
    }

    private void OnCustomizationChanged(object sender, RoutedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        ApplyCustomizationFromUi();
    }

    private void OnCustomizationTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        ApplyCustomizationFromUi();
    }

    private void ApplyCustomizationFromUi()
    {
        var c = _service.Customization;
        c.TrimEnabled = TrimCheckBox.IsChecked == true;
        c.TrimStart = TrimStartBox.Text ?? string.Empty;
        c.TrimEnd = TrimEndBox.Text ?? string.Empty;
        c.ForceKeyframeCut = ExactCutCheckBox.IsChecked == true;
        if (SponsorBlockCombo.SelectedIndex >= 0 && SponsorBlockCombo.SelectedIndex < SponsorModes.Length)
            c.SponsorBlock = SponsorModes[SponsorBlockCombo.SelectedIndex];
        if (SubtitlesCombo.SelectedIndex >= 0 && SubtitlesCombo.SelectedIndex < SubtitleModes.Length)
            c.Subtitles = SubtitleModes[SubtitlesCombo.SelectedIndex];
        c.EmbedChapters = ChaptersCheckBox.IsChecked == true;
        c.EmbedMetadata = MetadataCheckBox.IsChecked == true;
        c.AlsoSaveThumbnail = SaveThumbCheckBox.IsChecked == true;
        if (StreamsCountCombo.SelectedIndex >= 0 && StreamsCountCombo.SelectedIndex < StreamCounts.Length)
            c.ConcurrentFragments = StreamCounts[StreamsCountCombo.SelectedIndex];
        _service.PersistCustomization();
    }

    private void OnSelectPresetClick(object sender, RoutedEventArgs e)
    {
        if (sender is System.Windows.Controls.Button btn && btn.Tag is string raw && FormatPresetExtensions.FromWireValue(raw) is { } preset)
        {
            _service.SelectedPreset = preset;
            UpdatePresetHighlight();
        }
    }

    private void OnAllFormatsChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        if (AllFormatsComboBox.SelectedIndex >= 0 && AllFormatsComboBox.SelectedIndex < AllPresets.Length)
            _service.SelectedPreset = AllPresets[AllFormatsComboBox.SelectedIndex];
    }

    private void OnCookieBrowserChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_isUpdatingUiFromService) return;
        if (CookiesComboBox.SelectedIndex >= 0 && CookiesComboBox.SelectedIndex < ComboBrowsers.Length)
        {
            var chosen = ComboBrowsers[CookiesComboBox.SelectedIndex];
            _service.CookieBrowser = chosen;
            if (chosen == CookieBrowser.CookiesFile && !_service.HasValidCookiesFile)
                _service.ChooseCookiesFile();
        }
    }
}
