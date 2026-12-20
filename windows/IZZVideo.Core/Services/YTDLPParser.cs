using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using IZZVideo.Core.Models;

namespace IZZVideo.Core.Services;

public sealed class YTDLPParserException : Exception
{
    public YTDLPParserException(string message) : base(message) { }
}

public enum ParsedLineEventKind
{
    OutputFilePath,
    StreamDestination,
    Progress,
    PostProcess,
    AlreadyDownloaded,
    Log
}

public sealed record ParsedLineEvent(
    ParsedLineEventKind Kind,
    string? Path = null,
    bool IsAudioHint = false,
    double Percent = 0,
    string? Size = null,
    string? Speed = null,
    string? Eta = null,
    string? StageLabel = null,
    LogLevel Level = LogLevel.Info,
    string? Text = null
);

public static partial class YTDLPParser
{
    public const string OutputPathMarker = "__IZZVIDEO_PATH__:";
    public const string LegacyOutputPathMarker = "__EDITSGRAB_PATH__:";

    private static readonly HashSet<string> MediaExtensions = new(StringComparer.OrdinalIgnoreCase)
    {
        "m3u8", "mpd", "mp4", "m4v", "webm", "mov", "mkv", "mp3", "m4a", "wav", "flac"
    };

    private static readonly HashSet<string> MediaLastPathSegments = new(StringComparer.OrdinalIgnoreCase)
    {
        "master", "index", "playlist", "manifest"
    };

    public static bool IsValidSupportedUrl(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return false;
        var trimmed = raw.Trim();
        if (!Uri.TryCreate(trimmed, UriKind.Absolute, out var uri)) return false;
        var scheme = uri.Scheme.ToLowerInvariant();
        if (scheme is not ("http" or "https")) return false;
        return !string.IsNullOrEmpty(uri.Host) && uri.Host.Contains('.');
    }

    public static string NormalizedUrlString(string? raw) => (raw ?? string.Empty).Trim();

    public static Dictionary<string, string> BuildEnvironment(
        IDictionary<string, string>? baseEnv = null,
        string? additionalBinDirectory = null)
    {
        var env = baseEnv != null
            ? new Dictionary<string, string>(baseEnv, StringComparer.OrdinalIgnoreCase)
            : new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

        if (baseEnv == null)
        {
            foreach (System.Collections.DictionaryEntry entry in Environment.GetEnvironmentVariables())
            {
                if (entry.Key is string k && entry.Value is string v)
                {
                    env[k] = v;
                }
            }
        }

        var merged = new List<string>();
        if (!string.IsNullOrWhiteSpace(additionalBinDirectory))
        {
            merged.Add(additionalBinDirectory);
        }

        if (env.TryGetValue("PATH", out var existingPath) && !string.IsNullOrEmpty(existingPath))
        {
            foreach (var part in existingPath.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries))
            {
                var p = part.Trim();
                if (!string.IsNullOrEmpty(p) && !merged.Contains(p, StringComparer.OrdinalIgnoreCase))
                {
                    merged.Add(p);
                }
            }
        }

        env["PATH"] = string.Join(Path.PathSeparator, merged);
        env["PYTHONUNBUFFERED"] = "1";
        env["NO_COLOR"] = "1";
        env["PYTHONIOENCODING"] = "utf-8";
        return env;
    }

    public static List<string> BuildInfoArguments(
        string url,
        CookieBrowser cookies,
        string? cookiesFilePath = null,
        string ffmpegLocation = "ffmpeg",
        string? referer = null,
        string? userAgent = null)
    {
        var args = new List<string>
        {
            "--dump-single-json",
            "--no-playlist",
            "--no-warnings",
            "--color", "never",
            "--ffmpeg-location", ffmpegLocation
        };
        AppendCookieArguments(args, cookies, cookiesFilePath);
        AppendRequestHeaderArguments(args, referer, userAgent);
        args.Add("--");
        args.Add(NormalizedUrlString(url));
        return args;
    }

    public static string? NormalizeTimestamp(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return null;
        var trimmed = raw.Trim();
        if (string.Equals(trimmed, "inf", StringComparison.OrdinalIgnoreCase)) return "inf";

        if (double.TryParse(trimmed, NumberStyles.Float, CultureInfo.InvariantCulture, out var totalSec) && totalSec >= 0)
        {
            var secs = (int)Math.Round(totalSec);
            return string.Format(CultureInfo.InvariantCulture, "{0:D2}:{1:D2}:{2:D2}", secs / 3600, (secs % 3600) / 60, secs % 60);
        }

        var parts = trimmed.Split(':');
        if (parts.Length is < 2 or > 3) return null;
        var nums = new int[parts.Length];
        for (var i = 0; i < parts.Length; i++)
        {
            if (!int.TryParse(parts[i], out var v) || v < 0) return null;
            nums[i] = v;
        }

        return parts.Length == 2
            ? string.Format(CultureInfo.InvariantCulture, "00:{0:D2}:{1:D2}", nums[0], nums[1])
            : string.Format(CultureInfo.InvariantCulture, "{0:D2}:{1:D2}:{2:D2}", nums[0], nums[1], nums[2]);
    }

    public static string? FormatTrimSection(string? start, string? end)
    {
        var s = NormalizeTimestamp(start);
        var e = NormalizeTimestamp(end);
        if (s == null && e == null) return null;
        return $"*{s ?? "00:00:00"}-{e ?? "inf"}";
    }

    public static List<string> BuildDownloadArguments(
        string url,
        FormatPreset preset,
        CookieBrowser cookies,
        string? cookiesFilePath,
        string outputDirectory,
        string ffmpegLocation = "ffmpeg",
        string? referer = null,
        string? userAgent = null,
        string? pageTitleOverride = null,
        DownloadCustomization? customization = null)
    {
        customization ??= new DownloadCustomization();
        var args = new List<string>
        {
            "--no-playlist",
            "--newline",
            "--progress",
            "--color", "never",
            "--no-simulate",
            "--ffmpeg-location", ffmpegLocation
        };

        var fragments = Math.Clamp(customization.ConcurrentFragments, 1, 16);
        if (fragments > 1)
        {
            args.Add("-N");
            args.Add(fragments.ToString(CultureInfo.InvariantCulture));
        }

        AppendCookieArguments(args, cookies, cookiesFilePath);
        AppendRequestHeaderArguments(args, referer, userAgent);
        args.AddRange(preset.YtDlpArguments());

        if (customization.TrimEnabled && FormatTrimSection(customization.TrimStart, customization.TrimEnd) is { } section)
        {
            args.Add("--download-sections");
            args.Add(section);
            if (customization.ForceKeyframeCut)
            {
                args.Add("--force-keyframes-at-cuts");
            }
        }

        if (!preset.IsAudioOnly())
        {
            args.AddRange(customization.SponsorBlock.YtDlpArguments());
            args.AddRange(customization.Subtitles.YtDlpArguments());
            if (customization.EmbedChapters) args.Add("--embed-chapters");
        }

        if (customization.EmbedMetadata) args.Add("--embed-metadata");
        if (customization.AlsoSaveThumbnail)
        {
            args.Add("--write-thumbnail");
            args.Add("--convert-thumbnails");
            args.Add("jpg");
        }

        string template;
        if (IsDirectStreamOrOpaqueMediaUrl(url) && SanitizedOutputFilename(pageTitleOverride) is { } safeTitle)
        {
            template = $"{safeTitle} - %(id).24B.%(ext)s";
        }
        else
        {
            template = customization.FilenameTemplatePreset.TemplateString(customization.CustomFilenameTemplate);
        }

        args.AddRange(new[]
        {
            "-P", outputDirectory,
            "-o", template,
            "--print", $"after_move:{OutputPathMarker}%(filepath)s",
            "--",
            NormalizedUrlString(url)
        });
        return args;
    }

    public static string? SanitizeHeaderValue(string? raw)
    {
        if (raw == null) return null;
        var cleaned = raw.Replace("\r", string.Empty)
                         .Replace("\n", string.Empty)
                         .Replace("\0", string.Empty)
                         .Trim();
        return string.IsNullOrEmpty(cleaned) ? null : cleaned;
    }

    public static string? SanitizedOutputFilename(string? rawTitle)
    {
        if (string.IsNullOrWhiteSpace(rawTitle)) return null;
        var sb = new StringBuilder(rawTitle.Length);
        foreach (var ch in rawTitle)
        {
            if (ch is '/' or '\\' or ':' or '?' or '*' or '"' or '<' or '>' or '|' or '%' or '\r' or '\n' or '\t' or '\0' || ch < 0x20)
            {
                sb.Append(' ');
            }
            else
            {
                sb.Append(ch);
            }
        }
        var collapsed = string.Join(" ", sb.ToString().Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries))
                              .Trim('.', ' ');
        if (string.IsNullOrEmpty(collapsed)) return null;
        return collapsed.Length > 120 ? collapsed[..120].TrimEnd('.', ' ') : collapsed;
    }

    public static bool IsDirectStreamOrOpaqueMediaUrl(string rawUrl)
    {
        if (!Uri.TryCreate(NormalizedUrlString(rawUrl), UriKind.Absolute, out var uri))
            return false;

        var path = uri.AbsolutePath ?? string.Empty;
        var lastSegment = path.Split('/', StringSplitOptions.RemoveEmptyEntries).LastOrDefault() ?? string.Empty;
        var ext = Path.GetExtension(lastSegment).TrimStart('.');
        if (!string.IsNullOrEmpty(ext) && MediaExtensions.Contains(ext))
            return true;

        return MediaLastPathSegments.Contains(lastSegment);
    }

    private static void AppendRequestHeaderArguments(List<string> args, string? referer, string? userAgent)
    {
        if (SanitizeHeaderValue(referer) is { } cleanReferer && IsValidSupportedUrl(cleanReferer))
        {
            args.Add("--referer");
            args.Add(cleanReferer);
        }
        if (SanitizeHeaderValue(userAgent) is { } cleanUa)
        {
            args.Add("--user-agent");
            args.Add(cleanUa);
        }
    }

    private static void AppendCookieArguments(List<string> args, CookieBrowser cookies, string? cookiesFilePath)
    {
        if (cookies == CookieBrowser.CookiesFile)
        {
            if (!string.IsNullOrWhiteSpace(cookiesFilePath))
            {
                args.Add("--cookies");
                args.Add(cookiesFilePath.Trim());
            }
        }
        else if (cookies.CliValue() is { } cliBrowser)
        {
            args.Add("--cookies-from-browser");
            args.Add(cliBrowser);
        }
    }

    public static string ShellCommandPreview(string executable, IEnumerable<string> arguments)
    {
        var items = new List<string> { executable };
        items.AddRange(arguments);
        return string.Join(" ", items.Select(arg =>
            (arg.Contains(' ') || arg.Contains('[') || arg.Contains(']') || arg.Contains('%') || arg.Contains('(') || arg.Contains('*'))
                ? $"\"{arg}\""
                : arg));
    }

    public static VideoMetadata ParseMetadata(byte[] jsonBytes)
    {
        JsonDocument doc;
        try
        {
            doc = JsonDocument.Parse(jsonBytes);
        }
        catch (JsonException)
        {
            throw new YTDLPParserException("Could not parse metadata response from yt-dlp.");
        }

        using (doc)
        {
            if (doc.RootElement.ValueKind != JsonValueKind.Object)
                throw new YTDLPParserException("Could not parse metadata response from yt-dlp.");

            var root = doc.RootElement;
            JsonElement target;

            var hasTitle = TryGetNonEmptyString(root, "title", out _);
            var hasEntries = root.TryGetProperty("entries", out var entriesEl) && entriesEl.ValueKind == JsonValueKind.Array;

            if (hasTitle && !hasEntries) target = root;
            else if (hasEntries && entriesEl.GetArrayLength() > 0 && entriesEl[0].ValueKind == JsonValueKind.Object) target = entriesEl[0];
            else if (root.TryGetProperty("title", out _) || root.TryGetProperty("id", out _)) target = root;
            else throw new YTDLPParserException("No playable video information was found at that link.");

            var id = GetString(target, "id") ?? GetString(root, "id") ?? Guid.NewGuid().ToString();
            var rawTitle = GetString(target, "title")?.Trim();
            var title = !string.IsNullOrEmpty(rawTitle) ? rawTitle : "Untitled Video";

            var durationSeconds = GetDouble(target, "duration") ?? GetDouble(root, "duration");
            var durationString = GetString(target, "duration_string") ?? GetString(root, "duration_string");
            var isLive = GetBool(target, "is_live") ?? GetBool(root, "is_live") ?? false;
            var durationDisplay = FormatDuration(durationSeconds, durationString, isLive);

            var thumbnailUrl = ExtractThumbnailUrl(target, root);
            var uploader = FirstNonEmpty(
                GetString(target, "uploader"),
                GetString(target, "channel"),
                GetString(target, "uploader_id"),
                GetString(root, "uploader")
            );

            var rawExtractor = GetString(target, "extractor_key")
                ?? GetString(root, "extractor_key")
                ?? GetString(target, "extractor")
                ?? "Video";
            var platform = NormalizePlatformName(rawExtractor);

            var details = ExtractStreamDetails(target);
            var chapterCount = (target.TryGetProperty("chapters", out var chEl) && chEl.ValueKind == JsonValueKind.Array)
                ? chEl.GetArrayLength()
                : ((root.TryGetProperty("chapters", out var rchEl) && rchEl.ValueKind == JsonValueKind.Array) ? rchEl.GetArrayLength() : 0);

            var webpageUrl = GetString(target, "webpage_url") ?? GetString(root, "webpage_url") ?? string.Empty;

            return new VideoMetadata(
                id, title, durationSeconds, durationDisplay, thumbnailUrl,
                uploader, platform, details.ResolutionLabel, webpageUrl, isLive,
                details.MaxHeight, details.Fps, details.VideoCodec, details.AudioCodec,
                details.EstimatedFilesizeText, chapterCount, details.AvailableResolutions);
        }
    }

    public static string FormatDuration(double? seconds, string? fallbackString, bool isLive)
    {
        if (isLive) return "LIVE";
        if (seconds is >= 0)
        {
            var total = (int)Math.Round(seconds.Value, MidpointRounding.AwayFromZero);
            var hours = total / 3600;
            var minutes = (total % 3600) / 60;
            var secs = total % 60;
            return hours > 0
                ? string.Format(CultureInfo.InvariantCulture, "{0}:{1:D2}:{2:D2}", hours, minutes, secs)
                : string.Format(CultureInfo.InvariantCulture, "{0}:{1:D2}", minutes, secs);
        }

        if (!string.IsNullOrWhiteSpace(fallbackString))
        {
            var clean = fallbackString.Trim();
            if (double.TryParse(clean, NumberStyles.Float, CultureInfo.InvariantCulture, out var pureSeconds))
            {
                return FormatDuration(pureSeconds, null, false);
            }
            return clean;
        }

        return "--:--";
    }

    public static string NormalizePlatformName(string extractor)
    {
        var lower = extractor.ToLowerInvariant();
        if (lower.Contains("youtube")) return "YouTube";
        if (lower.Contains("instagram")) return "Instagram";
        if (lower.Contains("facebook") || lower == "fb") return "Facebook";
        if (lower.Contains("twitter") || lower == "x") return "X / Twitter";
        if (lower.Contains("tiktok")) return "TikTok";
        if (lower.Contains("vimeo")) return "Vimeo";
        return extractor;
    }

    private sealed record StreamDetails(
        string? ResolutionLabel,
        int? MaxHeight,
        double? Fps,
        string? VideoCodec,
        string? AudioCodec,
        string? EstimatedFilesizeText,
        IReadOnlyList<string> AvailableResolutions);

    private static StreamDetails ExtractStreamDetails(JsonElement dict)
    {
        var maxHeight = GetInt(dict, "height") ?? 0;
        double? maxFps = GetDouble(dict, "fps");
        var bestVideoCodec = CleanCodecName(GetString(dict, "vcodec"));
        var bestAudioCodec = CleanCodecName(GetString(dict, "acodec"));
        long bestFilesize = GetLong(dict, "filesize") ?? GetLong(dict, "filesize_approx") ?? 0;
        var seenHeights = new HashSet<int>();
        if (maxHeight > 0) seenHeights.Add(maxHeight);

        if (dict.TryGetProperty("formats", out var formats) && formats.ValueKind == JsonValueKind.Array)
        {
            foreach (var fmt in formats.EnumerateArray())
            {
                var vcodec = GetString(fmt, "vcodec");
                var acodec = GetString(fmt, "acodec");
                var hasVideo = !string.IsNullOrEmpty(vcodec) && !string.Equals(vcodec, "none", StringComparison.OrdinalIgnoreCase);
                var hasAudio = !string.IsNullOrEmpty(acodec) && !string.Equals(acodec, "none", StringComparison.OrdinalIgnoreCase);

                if (hasVideo && GetInt(fmt, "height") is int h && h > 0)
                {
                    seenHeights.Add(h);
                    if (h >= maxHeight)
                    {
                        if (h > maxHeight)
                        {
                            maxHeight = h;
                            bestVideoCodec = CleanCodecName(vcodec) ?? bestVideoCodec;
                        }
                        if (GetDouble(fmt, "fps") is double f)
                            maxFps = Math.Max(maxFps ?? 0, f);
                        var sz = GetLong(fmt, "filesize") ?? GetLong(fmt, "filesize_approx") ?? 0;
                        if (sz > bestFilesize) bestFilesize = sz;
                    }
                }
                if (hasAudio && bestAudioCodec == null)
                    bestAudioCodec = CleanCodecName(acodec);
            }
        }
        else if (dict.TryGetProperty("requested_formats", out var reqFormats) && reqFormats.ValueKind == JsonValueKind.Array)
        {
            foreach (var fmt in reqFormats.EnumerateArray())
            {
                if (GetInt(fmt, "height") is int h && h > maxHeight)
                    maxHeight = h;
            }
        }

        string? resLabel = maxHeight switch
        {
            >= 4320 => $"8K ({maxHeight}p)",
            >= 2160 => $"4K ({maxHeight}p)",
            >= 1440 => "1440p QHD",
            >= 1080 => "1080p HD",
            >= 720 => "720p HD",
            > 0 => $"{maxHeight}p",
            _ => null
        };

        var availableRes = seenHeights
            .OrderByDescending(h => h)
            .Take(5)
            .Select(h => h >= 4320 ? "8K" : h >= 2160 ? "4K" : $"{h}p")
            .ToList();

        string? sizeText = bestFilesize > 0 ? FormatFileSize(bestFilesize) : null;

        return new StreamDetails(
            resLabel,
            maxHeight > 0 ? maxHeight : null,
            maxFps,
            bestVideoCodec,
            bestAudioCodec,
            sizeText,
            availableRes);
    }

    private static string? CleanCodecName(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw) || string.Equals(raw, "none", StringComparison.OrdinalIgnoreCase))
            return null;
        var lower = raw.Trim().ToLowerInvariant();
        if (lower.StartsWith("avc1") || lower.Contains("h264")) return "H.264";
        if (lower.StartsWith("hev1") || lower.StartsWith("hvc1") || lower.Contains("hevc")) return "H.265";
        if (lower.StartsWith("vp9") || lower.StartsWith("vp09")) return "VP9";
        if (lower.StartsWith("av01") || lower.StartsWith("av1")) return "AV1";
        if (lower.StartsWith("mp4a") || lower.Contains("aac")) return "AAC";
        if (lower.Contains("opus")) return "Opus";
        return raw.Trim().ToUpperInvariant();
    }

    private static string FormatFileSize(long bytes)
    {
        if (bytes >= 1024L * 1024L * 1024L)
            return $"{bytes / (1024.0 * 1024.0 * 1024.0):0.##} GB";
        if (bytes >= 1024L * 1024L)
            return $"{bytes / (1024.0 * 1024.0):0.#} MB";
        return $"{Math.Max(1, bytes / 1024)} KB";
    }

    public static ParsedLineEvent ParseLine(string rawLine)
    {
        var line = rawLine.Trim();
        if (line.StartsWith(OutputPathMarker, StringComparison.Ordinal))
        {
            var path = line[OutputPathMarker.Length..].Trim();
            return new ParsedLineEvent(ParsedLineEventKind.OutputFilePath, Path: path);
        }
        if (line.StartsWith(LegacyOutputPathMarker, StringComparison.Ordinal))
        {
            var path = line[LegacyOutputPathMarker.Length..].Trim();
            return new ParsedLineEvent(ParsedLineEventKind.OutputFilePath, Path: path);
        }

        if (line.StartsWith("[download]", StringComparison.Ordinal))
        {
            if (ParseProgressLine(line) is { } parsedProgress)
                return parsedProgress;

            const string destPrefix = "[download] Destination: ";
            var destIdx = line.IndexOf(destPrefix, StringComparison.Ordinal);
            if (destIdx >= 0)
            {
                var path = line[(destIdx + destPrefix.Length)..].Trim();
                var lower = path.ToLowerInvariant();
                var isAudio = lower.EndsWith(".m4a", StringComparison.Ordinal)
                    || (lower.EndsWith(".webm", StringComparison.Ordinal) && lower.Contains(".f251"))
                    || lower.EndsWith(".mp3", StringComparison.Ordinal)
                    || lower.EndsWith(".wav", StringComparison.Ordinal)
                    || lower.EndsWith(".flac", StringComparison.Ordinal)
                    || lower.EndsWith(".opus", StringComparison.Ordinal)
                    || lower.EndsWith(".aac", StringComparison.Ordinal)
                    || lower.Contains(".f140.");
                return new ParsedLineEvent(ParsedLineEventKind.StreamDestination, Path: path, IsAudioHint: isAudio);
            }

            const string alreadyPrefix = "[download] ";
            const string alreadySuffix = " has already been downloaded";
            var alreadyIdx = line.IndexOf(alreadySuffix, StringComparison.Ordinal);
            if (alreadyIdx > alreadyPrefix.Length && line.StartsWith(alreadyPrefix, StringComparison.Ordinal))
            {
                var path = line[alreadyPrefix.Length..alreadyIdx].Trim();
                return new ParsedLineEvent(ParsedLineEventKind.AlreadyDownloaded, Path: path);
            }
        }

        const string mergePrefix = "[Merger] Merging formats into \"";
        var mergeIdx = line.IndexOf(mergePrefix, StringComparison.Ordinal);
        if (mergeIdx >= 0)
        {
            var path = line[(mergeIdx + mergePrefix.Length)..];
            if (path.EndsWith('"')) path = path[..^1];
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, Path: path, StageLabel: "Merging video & audio into MP4...");
        }

        const string extractPrefix = "[ExtractAudio] Destination: ";
        var extractIdx = line.IndexOf(extractPrefix, StringComparison.Ordinal);
        if (extractIdx >= 0)
        {
            var path = line[(extractIdx + extractPrefix.Length)..].Trim();
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, Path: path, StageLabel: "Extracting audio with ffmpeg...");
        }

        if (line.Contains("[VideoConvertor]", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, StageLabel: "Transcoding ProRes / MOV master...");
        if (line.StartsWith("[SponsorBlock]", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, StageLabel: "Applying SponsorBlock cuts...");
        if (line.StartsWith("[EmbedSubtitle]", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, StageLabel: "Embedding subtitles...");
        if (line.StartsWith("[ThumbnailsConvertor]", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, StageLabel: "Saving JPG thumbnail...");

        if (line.StartsWith("[Fixup", StringComparison.Ordinal)
            || line.StartsWith("[VideoRemuxer]", StringComparison.Ordinal)
            || line.StartsWith("[Metadata]", StringComparison.Ordinal)
            || line.StartsWith("[ffmpeg]", StringComparison.Ordinal))
        {
            return new ParsedLineEvent(ParsedLineEventKind.PostProcess, StageLabel: "Finalizing output file...");
        }

        if (line.Contains("ERROR:", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.Log, Level: LogLevel.Error, Text: line);
        if (line.Contains("WARNING:", StringComparison.Ordinal))
            return new ParsedLineEvent(ParsedLineEventKind.Log, Level: LogLevel.Warning, Text: line);

        return new ParsedLineEvent(ParsedLineEventKind.Log, Level: LogLevel.Info, Text: line);
    }

    [GeneratedRegex(@"^\[download\]\s+(\d+(?:\.\d+)?)%\s+of\s+~?\s*([^\s]+)\s+at\s+([^\s]+)\s+ETA\s+([^\s]+)")]
    private static partial Regex ProgressFullRegex();

    [GeneratedRegex(@"^\[download\]\s+(\d+(?:\.\d+)?)%\s+of\s+~?\s*([^\s]+)\s+in\s+([^\s]+)(?:\s+at\s+([^\s]+))?")]
    private static partial Regex ProgressCompleteRegex();

    [GeneratedRegex(@"^\[download\]\s+(\d+(?:\.\d+)?)%")]
    private static partial Regex ProgressMinimalRegex();

    private static ParsedLineEvent? ParseProgressLine(string line)
    {
        var fullMatch = ProgressFullRegex().Match(line);
        if (fullMatch.Success && double.TryParse(fullMatch.Groups[1].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var pct1))
        {
            var speed = fullMatch.Groups[3].Value == "Unknown" ? null : fullMatch.Groups[3].Value;
            var eta = fullMatch.Groups[4].Value == "Unknown" ? null : fullMatch.Groups[4].Value;
            return new ParsedLineEvent(ParsedLineEventKind.Progress, Percent: pct1, Size: fullMatch.Groups[2].Value, Speed: speed, Eta: eta);
        }

        var completeMatch = ProgressCompleteRegex().Match(line);
        if (completeMatch.Success && double.TryParse(completeMatch.Groups[1].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var pct2))
        {
            var speed = completeMatch.Groups[4].Success && !string.IsNullOrEmpty(completeMatch.Groups[4].Value)
                ? completeMatch.Groups[4].Value
                : null;
            return new ParsedLineEvent(ParsedLineEventKind.Progress, Percent: pct2, Size: completeMatch.Groups[2].Value, Speed: speed, Eta: "00:00");
        }

        var minimalMatch = ProgressMinimalRegex().Match(line);
        if (minimalMatch.Success && double.TryParse(minimalMatch.Groups[1].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var pct3))
        {
            return new ParsedLineEvent(ParsedLineEventKind.Progress, Percent: pct3);
        }

        return null;
    }

    public static bool IsLocalCookieAccessError(IEnumerable<string> lines)
    {
        var lower = string.Join("\n", lines).ToLowerInvariant();
        if (lower.Contains("could not find") && lower.Contains("cookies database"))
            return true;

        return lower.Contains("permission denied")
            || lower.Contains("operation not permitted")
            || (lower.Contains("could not copy") && lower.Contains("cookie"))
            || lower.Contains("could not decrypt")
            || lower.Contains("dpapi")
            || lower.Contains("app-bound encryption")
            || lower.Contains("database is locked")
            || lower.Contains("used by another process");
    }

    public static bool IsBotCheckOrAuthError(IEnumerable<string> lines)
    {
        var lower = string.Join("\n", lines).ToLowerInvariant();
        return lower.Contains("confirm you’re not a bot")
            || lower.Contains("confirm you're not a bot")
            || lower.Contains("sign in to confirm")
            || lower.Contains("redirected to the login page")
            || lower.Contains("exceeded the rate-limit")
            || lower.Contains("instagram api is not granting access")
            || lower.Contains("use --cookies-from-browser or --cookies")
            || lower.Contains("private video")
            || lower.Contains("login required");
    }

    public static bool IsExtractorFallbackEligibleError(IEnumerable<string> lines)
    {
        var lower = string.Join("\n", lines).ToLowerInvariant();
        return lower.Contains("unsupported url")
            || lower.Contains("no video formats found")
            || lower.Contains("unable to extract")
            || lower.Contains("requested format is not available");
    }

    public static bool IsDrmProtectionError(IEnumerable<string> lines)
    {
        var lower = string.Join("\n", lines).ToLowerInvariant();
        return lower.Contains("this video is drm protected")
            || lower.Contains("drm protected")
            || lower.Contains("widevine")
            || lower.Contains("fairplay");
    }

    public static string FriendlyErrorMessage(
        IEnumerable<string> lines,
        int exitCode,
        string requestedBrowserName = "Chrome",
        bool usedDirectFallback = false)
    {
        var lineList = lines as IList<string> ?? lines.ToList();
        var joined = string.Join("\n", lineList);
        var lower = joined.ToLowerInvariant();

        var isInstagramAuth = lower.Contains("[instagram]")
            || lower.Contains("redirected to the login page")
            || lower.Contains("exceeded the rate-limit")
            || lower.Contains("instagram api is not granting access");

        if (usedDirectFallback && IsBotCheckOrAuthError(lineList))
        {
            if (isInstagramAuth)
            {
                return $"Instagram blocked anonymous access, and {requestedBrowserName} cookies on Windows were locked/encrypted. Use the Browser Extension (Connect Video with live cookie sync), switch to Firefox, or import a cookies.txt file.";
            }
            return $"YouTube asked for bot verification, and {requestedBrowserName} cookies could not be decrypted automatically on Windows. Trigger download with Connect Video extension, switch to Firefox, or import cookies.txt.";
        }

        if (isInstagramAuth)
            return $"Instagram requires logged-in cookies. Use Connect Video Browser Extension on instagram.com (syncs cookies automatically), switch to Firefox, or import cookies.txt.";

        if (lower.Contains("confirm you’re not a bot") || lower.Contains("confirm you're not a bot"))
            return "YouTube requested bot verification. Use Connect Video Browser Extension, switch Browser Cookies to Firefox, or import cookies.txt.";

        if (lower.Contains("dpapi") || lower.Contains("app-bound encryption") || lower.Contains("could not decrypt") || lower.Contains("used by another process"))
            return $"{requestedBrowserName} locked/encrypted its local cookie database on Windows. Close {requestedBrowserName}, use Connect Video Browser Extension sync, switch to Firefox, or import cookies.txt.";

        if (lower.Contains("could not find") && lower.Contains("cookies"))
            return "Selected browser cookie profile was not found. Use Connect Video Browser Extension or import cookies.txt.";

        if (IsDrmProtectionError(lineList))
            return "This video uses DRM encryption (Widevine/PlayReady/FairPlay), which cannot be downloaded. Non-DRM web videos, HLS (.m3u8), and MP4 streams are supported.";

        if (lower.Contains("unsupported url"))
            return "No downloadable video was found directly on that URL. Open the page in Chrome/Edge/Brave with the IZZ Video extension, play the video for 1 second, and click Connect Video.";

        if (lower.Contains("video unavailable") || lower.Contains("private video"))
            return "Video is unavailable or private. Use logged-in browser extension cookie sync or import a cookies.txt file.";

        for (var i = lineList.Count - 1; i >= 0; i--)
        {
            var errLine = lineList[i];
            var idx = errLine.IndexOf("ERROR:", StringComparison.Ordinal);
            if (idx >= 0)
            {
                var cleaned = errLine[(idx + 6)..].Trim();
                return string.IsNullOrEmpty(cleaned) ? errLine : cleaned;
            }
        }

        return $"yt-dlp exited with status code {exitCode}. Open Logs below for details.";
    }

    private static bool TryGetNonEmptyString(JsonElement el, string prop, out string val)
    {
        val = string.Empty;
        if (el.TryGetProperty(prop, out var p) && p.ValueKind == JsonValueKind.String)
        {
            val = p.GetString() ?? string.Empty;
            return !string.IsNullOrEmpty(val);
        }
        return false;
    }

    private static string? GetString(JsonElement el, string prop) =>
        el.TryGetProperty(prop, out var p) && p.ValueKind == JsonValueKind.String ? p.GetString() : null;

    private static double? GetDouble(JsonElement el, string prop) =>
        el.TryGetProperty(prop, out var p) && p.ValueKind == JsonValueKind.Number && p.TryGetDouble(out var d) ? d : null;

    private static int? GetInt(JsonElement el, string prop) =>
        el.TryGetProperty(prop, out var p) && p.ValueKind == JsonValueKind.Number && p.TryGetInt32(out var i) ? i : null;

    private static long? GetLong(JsonElement el, string prop) =>
        el.TryGetProperty(prop, out var p) && p.ValueKind == JsonValueKind.Number && p.TryGetInt64(out var l) ? l : null;

    private static bool? GetBool(JsonElement el, string prop) =>
        el.TryGetProperty(prop, out var p) && p.ValueKind is JsonValueKind.True or JsonValueKind.False ? p.GetBoolean() : null;

    private static string? FirstNonEmpty(params string?[] candidates) =>
        candidates.Select(c => c?.Trim()).FirstOrDefault(c => !string.IsNullOrEmpty(c));

    private static string? ExtractThumbnailUrl(JsonElement target, JsonElement root)
    {
        if (GetString(target, "thumbnail") is { } direct && Uri.TryCreate(direct, UriKind.Absolute, out _))
            return direct;

        if (target.TryGetProperty("thumbnails", out var thumbs) && thumbs.ValueKind == JsonValueKind.Array)
        {
            for (var i = thumbs.GetArrayLength() - 1; i >= 0; i--)
            {
                if (GetString(thumbs[i], "url") is { } u && Uri.TryCreate(u, UriKind.Absolute, out _))
                    return u;
            }
        }

        if (GetString(root, "thumbnail") is { } rootThumb && Uri.TryCreate(rootThumb, UriKind.Absolute, out _))
            return rootThumb;

        return null;
    }
}
