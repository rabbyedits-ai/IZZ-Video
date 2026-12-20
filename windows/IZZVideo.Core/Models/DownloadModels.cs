using System.Runtime.InteropServices;

namespace IZZVideo.Core.Models;

public enum AppThemeMode
{
    SignalGlass,
    AppleGlass,
    OledBlack
}

public static class AppThemeModeExtensions
{
    public static string WireValue(this AppThemeMode mode) => mode switch
    {
        AppThemeMode.SignalGlass => "signalGlass",
        AppThemeMode.AppleGlass => "appleGlass",
        AppThemeMode.OledBlack => "oledBlack",
        _ => "signalGlass"
    };

    public static AppThemeMode FromWireValue(string? raw) => raw?.Trim().ToLowerInvariant() switch
    {
        "appleglass" => AppThemeMode.AppleGlass,
        "oledblack" => AppThemeMode.OledBlack,
        _ => AppThemeMode.SignalGlass
    };

    public static string DisplayName(this AppThemeMode mode) => mode switch
    {
        AppThemeMode.SignalGlass => "IZZ Signal Glass",
        AppThemeMode.AppleGlass => "Apple Liquid Glass",
        AppThemeMode.OledBlack => "IZZ Pure OLED",
        _ => "IZZ Signal Glass"
    };
}

public enum AppRunMode
{
    WindowAndTray,
    TrayOnly
}

public static class AppRunModeExtensions
{
    public static string WireValue(this AppRunMode mode) => mode switch
    {
        AppRunMode.TrayOnly => "trayOnly",
        _ => "windowAndTray"
    };

    public static AppRunMode FromWireValue(string? raw) => raw?.Trim().ToLowerInvariant() switch
    {
        "trayonly" or "menubaronly" => AppRunMode.TrayOnly,
        _ => AppRunMode.WindowAndTray
    };

    public static string DisplayName(this AppRunMode mode) => mode switch
    {
        AppRunMode.TrayOnly => "Tray Only",
        _ => "App + Tray"
    };
}

public enum FolderRoutingCategory
{
    Video4K,
    Video1080p,
    GeneralVideo,
    Audio,
    Thumbnails
}

public static class FolderRoutingCategoryExtensions
{
    public static string Label(this FolderRoutingCategory cat) => cat switch
    {
        FolderRoutingCategory.Video4K => "4K / Ultra HD",
        FolderRoutingCategory.Video1080p => "1080p Full HD",
        FolderRoutingCategory.GeneralVideo => "General Video",
        FolderRoutingCategory.Audio => "Audio (WAV / MP3 / FLAC)",
        FolderRoutingCategory.Thumbnails => "Thumbnails",
        _ => "Videos"
    };

    public static string ShortTag(this FolderRoutingCategory cat) => cat switch
    {
        FolderRoutingCategory.Video4K => "4K Folder",
        FolderRoutingCategory.Video1080p => "1080p Folder",
        FolderRoutingCategory.GeneralVideo => "Video Folder",
        FolderRoutingCategory.Audio => "Audio Folder",
        FolderRoutingCategory.Thumbnails => "Thumbnails",
        _ => "Default Folder"
    };

    public static string SubfolderName(this FolderRoutingCategory cat) => cat switch
    {
        FolderRoutingCategory.Video4K => "4K Videos",
        FolderRoutingCategory.Video1080p => "1080p Videos",
        FolderRoutingCategory.GeneralVideo => "Videos",
        FolderRoutingCategory.Audio => "Audio",
        FolderRoutingCategory.Thumbnails => "Thumbnails",
        _ => "Videos"
    };
}

public sealed class FolderRoutingConfig
{
    public bool SmartRoutingEnabled { get; set; } = true;
    public string DefaultFolder { get; set; } = string.Empty;
    public string Folder4K { get; set; } = string.Empty;
    public string Folder1080p { get; set; } = string.Empty;
    public string FolderGeneralVideo { get; set; } = string.Empty;
    public string FolderAudio { get; set; } = string.Empty;
    public string FolderThumbnails { get; set; } = string.Empty;

    public string GetCustomPath(FolderRoutingCategory cat) => cat switch
    {
        FolderRoutingCategory.Video4K => Folder4K,
        FolderRoutingCategory.Video1080p => Folder1080p,
        FolderRoutingCategory.GeneralVideo => FolderGeneralVideo,
        FolderRoutingCategory.Audio => FolderAudio,
        FolderRoutingCategory.Thumbnails => FolderThumbnails,
        _ => string.Empty
    };

    public void SetCustomPath(FolderRoutingCategory cat, string? path)
    {
        var cleaned = (path ?? string.Empty).Trim();
        switch (cat)
        {
            case FolderRoutingCategory.Video4K: Folder4K = cleaned; break;
            case FolderRoutingCategory.Video1080p: Folder1080p = cleaned; break;
            case FolderRoutingCategory.GeneralVideo: FolderGeneralVideo = cleaned; break;
            case FolderRoutingCategory.Audio: FolderAudio = cleaned; break;
            case FolderRoutingCategory.Thumbnails: FolderThumbnails = cleaned; break;
        }
    }

    public FolderRoutingCategory TargetCategory(FormatPreset preset, VideoMetadata? meta)
    {
        if (preset.IsAudioOnly()) return FolderRoutingCategory.Audio;
        var maxH = meta?.MaxHeight ?? 0;
        if (preset == FormatPreset.MaxQuality || (preset != FormatPreset.Hd1080 && maxH >= 2160))
            return FolderRoutingCategory.Video4K;
        if (preset == FormatPreset.Hd1080 || (maxH >= 1080 && maxH < 2160))
            return FolderRoutingCategory.Video1080p;
        return FolderRoutingCategory.GeneralVideo;
    }

    public (FolderRoutingCategory Category, string Path, bool IsCustomRoute) ResolveDestination(FormatPreset preset, VideoMetadata? meta)
    {
        var cat = TargetCategory(preset, meta);
        if (!SmartRoutingEnabled)
            return (cat, DefaultFolder, false);

        var candidate = GetCustomPath(cat).Trim();
        if (!string.IsNullOrEmpty(candidate))
            return (cat, candidate, true);

        return (cat, DefaultFolder, false);
    }

    public string ResolveThumbnailDirectory(string? fallbackVideoPath = null)
    {
        if (SmartRoutingEnabled && !string.IsNullOrWhiteSpace(FolderThumbnails))
            return FolderThumbnails.Trim();
        if (!string.IsNullOrWhiteSpace(fallbackVideoPath))
            return fallbackVideoPath;
        return DefaultFolder;
    }
}

public enum FormatPreset
{
    BestMP4,
    Hd1080,
    MaxQuality,
    ProResMOV,
    AudioWAV,
    AudioFLAC,
    AudioMP3,
    AudioM4A
}

public static class FormatPresetExtensions
{
    public static bool IsAudioOnly(this FormatPreset preset) => preset is
        FormatPreset.AudioWAV or FormatPreset.AudioFLAC or FormatPreset.AudioMP3 or FormatPreset.AudioM4A;

    public static string WireValue(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => "bestMP4",
        FormatPreset.Hd1080 => "hd1080",
        FormatPreset.MaxQuality => "maxQuality",
        FormatPreset.ProResMOV => "proResMOV",
        FormatPreset.AudioWAV => "audioWAV",
        FormatPreset.AudioFLAC => "audioFLAC",
        FormatPreset.AudioMP3 => "audioMP3",
        FormatPreset.AudioM4A => "audioM4A",
        _ => "bestMP4"
    };

    public static FormatPreset? FromWireValue(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        return raw.Trim().ToLowerInvariant() switch
        {
            "bestmp4" or "best_mp4" or "mp4" or "premiere" => FormatPreset.BestMP4,
            "hd1080" or "1080p" or "1080" or "fhd" => FormatPreset.Hd1080,
            "maxquality" or "max_quality" or "4k" or "best" or "max" => FormatPreset.MaxQuality,
            "proresmov" or "prores" or "mov" => FormatPreset.ProResMOV,
            "audiowav" or "audio_wav" or "wav" => FormatPreset.AudioWAV,
            "audioflac" or "flac" => FormatPreset.AudioFLAC,
            "audiomp3" or "audio_mp3" or "mp3" => FormatPreset.AudioMP3,
            "audiom4a" or "m4a" or "aac" => FormatPreset.AudioM4A,
            _ => null
        };
    }

    public static string Title(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => "Best MP4 (H.264 Ready)",
        FormatPreset.Hd1080 => "1080p Full HD (NLE)",
        FormatPreset.MaxQuality => "4K / Max Ultra HD",
        FormatPreset.ProResMOV => "Apple ProRes 422 (.mov)",
        FormatPreset.AudioWAV => "Audio WAV (Lossless)",
        FormatPreset.AudioFLAC => "Audio FLAC (Lossless)",
        FormatPreset.AudioMP3 => "Audio MP3 (320k V0)",
        FormatPreset.AudioM4A => "Audio M4A (AAC)",
        _ => "Best MP4 (H.264 Ready)"
    };

    public static string ShortLabel(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => "Best MP4",
        FormatPreset.Hd1080 => "1080p HD",
        FormatPreset.MaxQuality => "4K Max",
        FormatPreset.ProResMOV => "ProRes",
        FormatPreset.AudioWAV => "WAV",
        FormatPreset.AudioFLAC => "FLAC",
        FormatPreset.AudioMP3 => "MP3",
        FormatPreset.AudioM4A => "M4A",
        _ => "Best MP4"
    };

    public static string BadgeText(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => "H.264 + AAC",
        FormatPreset.Hd1080 => "1080P MP4",
        FormatPreset.MaxQuality => "4K / 8K MP4",
        FormatPreset.ProResMOV => "PRORES .MOV",
        FormatPreset.AudioWAV => "PCM WAV",
        FormatPreset.AudioFLAC => "LOSSLESS",
        FormatPreset.AudioMP3 => "MP3 V0",
        FormatPreset.AudioM4A => "M4A AAC",
        _ => "H.264 + AAC"
    };

    public static string Subtitle(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => "Prefers H.264 MP4 + M4A for smooth Premiere Pro / DaVinci playback",
        FormatPreset.Hd1080 => "1080p MP4 — auto-routes to your 1080p folder",
        FormatPreset.MaxQuality => "Highest 4K/8K stream — auto-routes to your 4K folder",
        FormatPreset.ProResMOV => "Transcodes to Apple ProRes 422 MOV + PCM audio for NLE timelines",
        FormatPreset.AudioWAV => "Uncompressed studio PCM WAV — routes to Audio folder",
        FormatPreset.AudioFLAC => "Lossless FLAC audio — routes to Audio folder",
        FormatPreset.AudioMP3 => "High-quality V0 MP3 — routes to Audio folder",
        FormatPreset.AudioM4A => "Native AAC M4A — routes to Audio folder",
        _ => ""
    };

    public static string[] YtDlpArguments(this FormatPreset preset) => preset switch
    {
        FormatPreset.BestMP4 => new[]
        {
            "-f", "bestvideo[vcodec^=avc][ext=mp4]+bestaudio[ext=m4a]/bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
            "--merge-output-format", "mp4"
        },
        FormatPreset.Hd1080 => new[]
        {
            "-S", "res:1080,ext:mp4:m4a",
            "-f", "bestvideo[height<=1080]+bestaudio/best[height<=1080]/best",
            "--merge-output-format", "mp4"
        },
        FormatPreset.MaxQuality => new[]
        {
            "-f", "bestvideo+bestaudio/best",
            "--merge-output-format", "mp4"
        },
        FormatPreset.ProResMOV => new[]
        {
            "-f", "bestvideo+bestaudio/best",
            "--recode-video", "mov",
            "--postprocessor-args", "VideoConvertor:-c:v prores_ks -profile:v 2 -pix_fmt yuv422p10le -c:a pcm_s16le"
        },
        FormatPreset.AudioWAV => new[] { "-x", "--audio-format", "wav" },
        FormatPreset.AudioFLAC => new[] { "-x", "--audio-format", "flac" },
        FormatPreset.AudioMP3 => new[] { "-x", "--audio-format", "mp3", "--audio-quality", "0" },
        FormatPreset.AudioM4A => new[] { "-x", "--audio-format", "m4a" },
        _ => Array.Empty<string>()
    };
}

public enum SponsorBlockMode
{
    Off,
    MarkChapters,
    RemoveSponsors,
    RemoveAllNonContent
}

public static class SponsorBlockModeExtensions
{
    public static string DisplayName(this SponsorBlockMode m) => m switch
    {
        SponsorBlockMode.MarkChapters => "Mark Chapters",
        SponsorBlockMode.RemoveSponsors => "Skip Sponsors",
        SponsorBlockMode.RemoveAllNonContent => "Strip All (Sponsor/Intro/Outro)",
        _ => "Off"
    };

    public static string[] YtDlpArguments(this SponsorBlockMode m) => m switch
    {
        SponsorBlockMode.MarkChapters => new[] { "--sponsorblock-mark", "all" },
        SponsorBlockMode.RemoveSponsors => new[] { "--sponsorblock-remove", "sponsor" },
        SponsorBlockMode.RemoveAllNonContent => new[] { "--sponsorblock-remove", "sponsor,intro,outro,selfpromo" },
        _ => Array.Empty<string>()
    };
}

public enum SubtitleMode
{
    Off,
    EmbedSRT,
    SaveExternalSRT
}

public static class SubtitleModeExtensions
{
    public static string DisplayName(this SubtitleMode s) => s switch
    {
        SubtitleMode.EmbedSRT => "Embed Subtitles",
        SubtitleMode.SaveExternalSRT => "Save .srt File",
        _ => "Off"
    };

    public static string[] YtDlpArguments(this SubtitleMode s) => s switch
    {
        SubtitleMode.EmbedSRT => new[] { "--write-subs", "--write-auto-subs", "--sub-langs", "en.*,bn.*", "--sub-format", "srt/best", "--embed-subs" },
        SubtitleMode.SaveExternalSRT => new[] { "--write-subs", "--write-auto-subs", "--sub-langs", "en.*,bn.*", "--convert-subs", "srt" },
        _ => Array.Empty<string>()
    };
}

public enum FilenameTemplatePreset
{
    TitleDefault,
    ChannelTitle,
    DateTitleRes,
    Custom
}

public static class FilenameTemplatePresetExtensions
{
    public static string DisplayName(this FilenameTemplatePreset t) => t switch
    {
        FilenameTemplatePreset.ChannelTitle => "Channel - Title",
        FilenameTemplatePreset.DateTitleRes => "Date - Title [Resolution]",
        FilenameTemplatePreset.Custom => "Custom Template",
        _ => "Title (Default)"
    };

    public static string TemplateString(this FilenameTemplatePreset t, string? customTemplate) => t switch
    {
        FilenameTemplatePreset.ChannelTitle => "%(uploader,channel|Creator)s - %(title).160B.%(ext)s",
        FilenameTemplatePreset.DateTitleRes => "%(upload_date>%Y-%m-%d|NA)s - %(title).140B [%(resolution,height|Best)s].%(ext)s",
        FilenameTemplatePreset.Custom => string.IsNullOrWhiteSpace(customTemplate) ? "%(title).200B.%(ext)s" : customTemplate.Trim(),
        _ => "%(title).200B.%(ext)s"
    };
}

public sealed class DownloadCustomization
{
    public bool TrimEnabled { get; set; }
    public string TrimStart { get; set; } = string.Empty;
    public string TrimEnd { get; set; } = string.Empty;
    public bool ForceKeyframeCut { get; set; }
    public SponsorBlockMode SponsorBlock { get; set; } = SponsorBlockMode.Off;
    public SubtitleMode Subtitles { get; set; } = SubtitleMode.Off;
    public bool EmbedChapters { get; set; } = true;
    public bool EmbedMetadata { get; set; } = true;
    public bool AlsoSaveThumbnail { get; set; }
    public int ConcurrentFragments { get; set; } = 4;
    public FilenameTemplatePreset FilenameTemplatePreset { get; set; } = FilenameTemplatePreset.TitleDefault;
    public string CustomFilenameTemplate { get; set; } = "%(title).180B [%(height|Best)sp].%(ext)s";
}

public sealed record DownloadHistoryItem(
    Guid Id,
    string Title,
    string Url,
    string? OutputPath,
    string PresetLabel,
    string Platform,
    string RoutingLabel,
    DateTimeOffset CompletedAt
);

public enum CookieBrowser
{
    Chrome,
    Edge,
    Brave,
    Firefox,
    CookiesFile,
    None
}

public static class CookieBrowserExtensions
{
    public static string WireValue(this CookieBrowser browser) => browser switch
    {
        CookieBrowser.Chrome => "chrome",
        CookieBrowser.Edge => "edge",
        CookieBrowser.Brave => "brave",
        CookieBrowser.Firefox => "firefox",
        CookieBrowser.CookiesFile => "cookiesFile",
        CookieBrowser.None => "none",
        _ => "chrome"
    };

    public static CookieBrowser? FromWireValue(string? raw) => raw?.Trim().ToLowerInvariant() switch
    {
        "chrome" => CookieBrowser.Chrome,
        "edge" => CookieBrowser.Edge,
        "brave" => CookieBrowser.Brave,
        "firefox" => CookieBrowser.Firefox,
        "cookiesfile" => CookieBrowser.CookiesFile,
        "none" => CookieBrowser.None,
        _ => null
    };

    public static string DisplayName(this CookieBrowser browser) => browser switch
    {
        CookieBrowser.Chrome => "Chrome",
        CookieBrowser.Edge => "Edge",
        CookieBrowser.Brave => "Brave",
        CookieBrowser.Firefox => "Firefox",
        CookieBrowser.CookiesFile => "cookies.txt",
        CookieBrowser.None => "None",
        _ => "Chrome"
    };

    public static string? CliValue(this CookieBrowser browser) => browser switch
    {
        CookieBrowser.Chrome => "chrome",
        CookieBrowser.Edge => "edge",
        CookieBrowser.Brave => "brave",
        CookieBrowser.Firefox => "firefox",
        _ => null
    };

    public static string HelperText(this CookieBrowser browser) => browser switch
    {
        CookieBrowser.Chrome => "Uses Chrome cookies (recommended: use Browser Extension sync on Windows)",
        CookieBrowser.Edge => "Uses Microsoft Edge cookies (auto-falls back if unavailable)",
        CookieBrowser.Brave => "Uses Brave cookies (auto-falls back if unavailable)",
        CookieBrowser.Firefox => "Uses Firefox cookies cleanly on Windows without Chrome DPAPI lockouts",
        CookieBrowser.CookiesFile => "Uses an exported Netscape cookies.txt file",
        CookieBrowser.None => "Disabled — direct request without browser cookies",
        _ => ""
    };
}

public sealed record VideoMetadata(
    string Id,
    string Title,
    double? DurationSeconds,
    string DurationDisplay,
    string? ThumbnailUrl,
    string? Uploader,
    string Platform,
    string? ResolutionLabel,
    string WebpageUrl,
    bool IsLive,
    int? MaxHeight = null,
    double? Fps = null,
    string? VideoCodec = null,
    string? AudioCodec = null,
    string? EstimatedFilesizeText = null,
    int ChapterCount = 0,
    IReadOnlyList<string>? AvailableResolutions = null
);

public sealed record DownloadProgress(
    double Fraction = 0,
    string PercentText = "0%",
    string SpeedText = "--",
    string EtaText = "--",
    string SizeText = "",
    string StageText = "Starting...",
    bool IsIndeterminate = true
);

public enum DownloadStageKind
{
    Idle,
    Downloading,
    Completed,
    Cancelled,
    Failed
}

public sealed record DownloadStage(
    DownloadStageKind Kind,
    string? OutputPath = null,
    string? ErrorMessage = null
)
{
    public bool IsActive => Kind == DownloadStageKind.Downloading;

    public static DownloadStage Idle() => new(DownloadStageKind.Idle);
    public static DownloadStage Downloading() => new(DownloadStageKind.Downloading);
    public static DownloadStage Completed(string? outputPath) => new(DownloadStageKind.Completed, OutputPath: outputPath);
    public static DownloadStage Cancelled() => new(DownloadStageKind.Cancelled);
    public static DownloadStage Failed(string message) => new(DownloadStageKind.Failed, ErrorMessage: message);
}

public enum LogLevel
{
    Command,
    Info,
    Progress,
    Warning,
    Error
}

public sealed record LogEntry(
    Guid Id,
    DateTimeOffset Timestamp,
    LogLevel Level,
    string Message
)
{
    public static LogEntry Create(LogLevel level, string message) =>
        new(Guid.NewGuid(), DateTimeOffset.Now, level, message);
}

public sealed class ToolPaths
{
    public string YtDlpPath { get; }
    public string FfmpegPath { get; }
    public string FfprobePath { get; }
    public string DenoPath { get; }
    public string? BundledBinDirectory { get; }

    public bool YtDlpAvailable { get; }
    public bool FfmpegAvailable { get; }
    public bool FfprobeAvailable { get; }
    public bool DenoAvailable { get; }
    public bool IsStandaloneBundled { get; }

    public ToolPaths(
        string? ytDlpPath = null,
        string? ffmpegPath = null,
        string? ffprobePath = null,
        string? denoPath = null)
    {
        var ext = RuntimeInformation.IsOSPlatform(OSPlatform.Windows) ? ".exe" : string.Empty;
        var dirs = CandidateBinDirectories();

        YtDlpPath = ytDlpPath ?? ResolveBinary("yt-dlp" + ext, dirs);
        FfmpegPath = ffmpegPath ?? ResolveBinary("ffmpeg" + ext, dirs);
        FfprobePath = ffprobePath ?? ResolveBinary("ffprobe" + ext, dirs);
        DenoPath = denoPath ?? ResolveBinary("deno" + ext, dirs);

        YtDlpAvailable = File.Exists(YtDlpPath);
        FfmpegAvailable = File.Exists(FfmpegPath);
        FfprobeAvailable = File.Exists(FfprobePath);
        DenoAvailable = File.Exists(DenoPath);

        var bundleBin = AppBundledBinDirectory();
        var vendorBin = DevVendorBinDirectory();
        if (bundleBin != null && YtDlpPath.StartsWith(bundleBin, StringComparison.OrdinalIgnoreCase) && FfmpegPath.StartsWith(bundleBin, StringComparison.OrdinalIgnoreCase))
        {
            BundledBinDirectory = bundleBin;
            IsStandaloneBundled = true;
        }
        else if (vendorBin != null && YtDlpPath.StartsWith(vendorBin, StringComparison.OrdinalIgnoreCase) && FfmpegPath.StartsWith(vendorBin, StringComparison.OrdinalIgnoreCase))
        {
            BundledBinDirectory = vendorBin;
            IsStandaloneBundled = true;
        }
        else
        {
            BundledBinDirectory = null;
            IsStandaloneBundled = false;
        }
    }

    public string FfmpegDirectoryPath => Path.GetDirectoryName(FfmpegPath) ?? AppContext.BaseDirectory;

    private static string? AppBundledBinDirectory()
    {
        var binDir = Path.Combine(AppContext.BaseDirectory, "bin");
        return Directory.Exists(binDir) ? binDir : null;
    }

    private static string? DevVendorBinDirectory()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        for (var i = 0; i < 7 && dir != null; i++)
        {
            var winVendor = Path.Combine(dir.FullName, "windows", "Vendor", "bin");
            if (Directory.Exists(winVendor)) return winVendor;
            var macVendor = Path.Combine(dir.FullName, "Vendor", "bin");
            if (Directory.Exists(macVendor)) return macVendor;
            dir = dir.Parent;
        }
        return null;
    }

    private static List<string> CandidateBinDirectories()
    {
        var dirs = new List<string>();
        if (AppBundledBinDirectory() is { } b) dirs.Add(b);
        if (DevVendorBinDirectory() is { } v) dirs.Add(v);

        var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? string.Empty;
        foreach (var part in pathEnv.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
        {
            var trimmed = part.Trim();
            if (!string.IsNullOrEmpty(trimmed) && !dirs.Contains(trimmed, StringComparer.OrdinalIgnoreCase))
            {
                dirs.Add(trimmed);
            }
        }
        return dirs;
    }

    private static string ResolveBinary(string fileName, List<string> directories)
    {
        foreach (var dir in directories)
        {
            var candidate = Path.Combine(dir, fileName);
            if (File.Exists(candidate)) return candidate;
        }
        return Path.Combine(AppBundledBinDirectory() ?? AppContext.BaseDirectory, fileName);
    }
}
