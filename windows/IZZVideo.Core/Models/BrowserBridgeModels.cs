using System.Text;
using System.Text.Json.Serialization;
using IZZVideo.Core.Services;

namespace IZZVideo.Core.Models;

public sealed class BrowserCookieItem
{
    [JsonPropertyName("domain")]
    public string Domain { get; set; } = string.Empty;

    [JsonPropertyName("path")]
    public string Path { get; set; } = "/";

    [JsonPropertyName("secure")]
    public bool Secure { get; set; } = true;

    [JsonPropertyName("expirationDate")]
    public double? ExpirationDate { get; set; }

    [JsonPropertyName("name")]
    public string Name { get; set; } = string.Empty;

    [JsonPropertyName("value")]
    public string Value { get; set; } = string.Empty;

    [JsonPropertyName("httpOnly")]
    public bool? HttpOnly { get; set; }
}

public sealed class BrowserGrabRequest
{
    [JsonPropertyName("url")]
    public string Url { get; set; } = string.Empty;

    [JsonPropertyName("preset")]
    public string? PresetRaw { get; set; }

    [JsonIgnore]
    public FormatPreset? Preset => FormatPresetExtensions.FromWireValue(PresetRaw);

    [JsonPropertyName("autoStart")]
    public bool? AutoStart { get; set; } = true;

    [JsonPropertyName("source")]
    public string? Source { get; set; }

    [JsonPropertyName("browserName")]
    public string? BrowserName { get; set; }

    [JsonPropertyName("cookies")]
    public List<BrowserCookieItem>? Cookies { get; set; }

    [JsonPropertyName("referer")]
    public string? Referer { get; set; }

    [JsonPropertyName("userAgent")]
    public string? UserAgent { get; set; }

    [JsonPropertyName("pageTitle")]
    public string? PageTitle { get; set; }

    [JsonPropertyName("fallbackStreams")]
    public List<string>? FallbackStreams { get; set; }
}

public sealed record QueuedGrabRequest(
    Guid Id,
    string Url,
    FormatPreset Preset,
    string SourceLabel,
    string? ExtensionCookiesPath = null,
    int ExtensionCookieCount = 0,
    string? ExtensionBrowserName = null,
    string? Referer = null,
    string? UserAgent = null,
    string? PageTitle = null,
    IReadOnlyList<string>? FallbackStreams = null
);

public sealed class BridgeHealthResponse
{
    [JsonPropertyName("ok")]
    public bool Ok { get; set; }

    [JsonPropertyName("app")]
    public string App { get; set; } = "IZZ Video";

    [JsonPropertyName("version")]
    public string Version { get; set; } = "2.0.0";

    [JsonPropertyName("port")]
    public int Port { get; set; }

    [JsonPropertyName("stage")]
    public string Stage { get; set; } = "idle";

    [JsonPropertyName("percent")]
    public double Percent { get; set; }

    [JsonPropertyName("activeURL")]
    public string? ActiveUrl { get; set; }

    [JsonPropertyName("activeTitle")]
    public string? ActiveTitle { get; set; }

    [JsonPropertyName("speedText")]
    public string? SpeedText { get; set; }

    [JsonPropertyName("etaText")]
    public string? EtaText { get; set; }

    [JsonPropertyName("queueCount")]
    public int QueueCount { get; set; }

    [JsonPropertyName("ytDlpAvailable")]
    public bool YtDlpAvailable { get; set; }

    [JsonPropertyName("ffmpegAvailable")]
    public bool FfmpegAvailable { get; set; }

    [JsonPropertyName("supportsExtensionCookies")]
    public bool SupportsExtensionCookies { get; set; } = true;
}

public sealed class BridgeGrabResponse
{
    [JsonPropertyName("ok")]
    public bool Ok { get; set; }

    [JsonPropertyName("accepted")]
    public bool Accepted { get; set; }

    [JsonPropertyName("queued")]
    public bool Queued { get; set; }

    [JsonPropertyName("queuePosition")]
    public int QueuePosition { get; set; }

    [JsonPropertyName("url")]
    public string Url { get; set; } = string.Empty;

    [JsonPropertyName("preset")]
    public string Preset { get; set; } = "bestMP4";

    [JsonPropertyName("cookiesSynced")]
    public int CookiesSynced { get; set; }

    [JsonPropertyName("message")]
    public string Message { get; set; } = string.Empty;
}

public static class IZZDeepLink
{
    public const string Scheme = "izzvideo";
    public static readonly string[] SupportedSchemes = { "izzvideo", "editsgrab" };

    public static BrowserGrabRequest? Parse(string rawUri)
    {
        if (!Uri.TryCreate(rawUri?.Trim(), UriKind.Absolute, out var uri))
            return null;

        if (!SupportedSchemes.Any(s => string.Equals(uri.Scheme, s, StringComparison.OrdinalIgnoreCase)))
            return null;

        var host = (uri.Host ?? string.Empty).ToLowerInvariant();
        var path = (uri.AbsolutePath ?? string.Empty).ToLowerInvariant();
        var isGrabRoute = string.IsNullOrEmpty(host) || host == "grab" || path == "/grab" || string.IsNullOrEmpty(path);
        if (!isGrabRoute) return null;

        var query = ParseQueryString(uri.Query);
        var rawTarget = GetQuery(query, "url") ?? GetQuery(query, "u");
        if (string.IsNullOrWhiteSpace(rawTarget)) return null;

        var normalizedTarget = YTDLPParser.NormalizedUrlString(rawTarget);
        if (!YTDLPParser.IsValidSupportedUrl(normalizedTarget)) return null;

        var presetRaw = GetQuery(query, "preset") ?? GetQuery(query, "format");
        var preset = FormatPresetExtensions.FromWireValue(presetRaw);
        var autoStart = ParseBool(GetQuery(query, "autostart") ?? GetQuery(query, "auto"), true);
        var source = GetQuery(query, "source") ?? "url-scheme";
        var browserName = GetQuery(query, "browser");
        var referer = GetQuery(query, "referer") ?? GetQuery(query, "ref");
        var pageTitle = GetQuery(query, "title");

        return new BrowserGrabRequest
        {
            Url = normalizedTarget,
            PresetRaw = preset?.WireValue(),
            AutoStart = autoStart,
            Source = source,
            BrowserName = browserName,
            Referer = referer,
            PageTitle = pageTitle
        };
    }

    public static string? MakeUrl(string targetUrl, FormatPreset? preset = null, bool autoStart = true, string? source = null)
    {
        if (string.IsNullOrWhiteSpace(targetUrl)) return null;
        var sb = new StringBuilder();
        sb.Append(Scheme).Append("://grab?url=").Append(Uri.EscapeDataString(targetUrl));
        if (preset.HasValue)
        {
            sb.Append("&preset=").Append(Uri.EscapeDataString(preset.Value.WireValue()));
        }
        sb.Append("&autostart=").Append(autoStart ? "1" : "0");
        if (!string.IsNullOrEmpty(source))
        {
            sb.Append("&source=").Append(Uri.EscapeDataString(source));
        }
        return sb.ToString();
    }

    private static Dictionary<string, string> ParseQueryString(string query)
    {
        var dict = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (string.IsNullOrEmpty(query)) return dict;
        var trimmed = query.StartsWith('?') ? query[1..] : query;
        foreach (var pair in trimmed.Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var idx = pair.IndexOf('=');
            if (idx < 0)
            {
                var k = Uri.UnescapeDataString(pair.Replace('+', ' '));
                dict[k] = string.Empty;
            }
            else
            {
                var k = Uri.UnescapeDataString(pair[..idx].Replace('+', ' '));
                var v = Uri.UnescapeDataString(pair[(idx + 1)..].Replace('+', ' '));
                dict[k] = v;
            }
        }
        return dict;
    }

    private static string? GetQuery(Dictionary<string, string> query, string key) =>
        query.TryGetValue(key, out var val) ? val : null;

    private static bool ParseBool(string? raw, bool defaultValue)
    {
        if (string.IsNullOrWhiteSpace(raw)) return defaultValue;
        return raw.Trim().ToLowerInvariant() switch
        {
            "0" or "false" or "no" or "off" => false,
            "1" or "true" or "yes" or "on" => true,
            _ => defaultValue
        };
    }
}

public static class NetscapeCookieWriter
{
    public static string SanitizedField(string? raw)
    {
        if (string.IsNullOrEmpty(raw)) return string.Empty;
        return raw.Replace("\r", string.Empty)
                  .Replace("\n", string.Empty)
                  .Replace("\t", string.Empty)
                  .Replace("\0", string.Empty);
    }

    public static (string Content, int Count) Format(IEnumerable<BrowserCookieItem> cookies)
    {
        var lines = new List<string>
        {
            "# Netscape HTTP Cookie File",
            "# Generated locally by IZZ Video Browser Integration",
            string.Empty
        };

        var count = 0;
        foreach (var cookie in cookies)
        {
            var domain = SanitizedField(cookie.Domain).Trim();
            var name = SanitizedField(cookie.Name).Trim();
            if (string.IsNullOrEmpty(domain) || string.IsNullOrEmpty(name))
                continue;

            var rawPath = SanitizedField(cookie.Path);
            var path = string.IsNullOrEmpty(rawPath) ? "/" : rawPath;
            var value = SanitizedField(cookie.Value);
            var includeSubdomains = domain.StartsWith('.') ? "TRUE" : "FALSE";
            var domainColumn = (cookie.HttpOnly == true && !domain.StartsWith("#HttpOnly_", StringComparison.Ordinal))
                ? $"#HttpOnly_{domain}"
                : domain;
            var secureFlag = cookie.Secure ? "TRUE" : "FALSE";
            var expiryEpoch = (cookie.ExpirationDate is double exp && double.IsFinite(exp) && exp > 0)
                ? ((long)exp).ToString()
                : "0";

            lines.Add(string.Join('\t', domainColumn, includeSubdomains, path, secureFlag, expiryEpoch, name, value));
            count++;
        }

        return (string.Join("\n", lines) + "\n", count);
    }

    public static int Write(IEnumerable<BrowserCookieItem> cookies, string filePath)
    {
        var (content, count) = Format(cookies);
        var dir = Path.GetDirectoryName(filePath);
        if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
        {
            Directory.CreateDirectory(dir);
        }
        File.WriteAllText(filePath, content, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
        return count;
    }
}

public static class LocalBridgeOriginPolicy
{
    public static bool IsAllowedOrigin(string? rawOrigin)
    {
        if (string.IsNullOrWhiteSpace(rawOrigin))
            return true;

        if (!Uri.TryCreate(rawOrigin.Trim(), UriKind.Absolute, out var uri))
            return false;

        var scheme = uri.Scheme.ToLowerInvariant();
        if (scheme is "chrome-extension" or "moz-extension" or "safari-web-extension")
        {
            return !string.IsNullOrEmpty(uri.Host);
        }

        if (scheme == "http")
        {
            var host = uri.Host.ToLowerInvariant();
            return host == "127.0.0.1" || host == "localhost";
        }

        return false;
    }
}
