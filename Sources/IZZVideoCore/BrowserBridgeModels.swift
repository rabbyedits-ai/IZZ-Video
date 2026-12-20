import Foundation

/// A single cookie captured by the browser companion extension for yt-dlp handoff.
public struct BrowserCookieItem: Codable, Equatable, Sendable {
    public let domain: String
    public let path: String
    public let secure: Bool
    public let expirationDate: Double?
    public let name: String
    public let value: String
    public let httpOnly: Bool?

    public init(
        domain: String,
        path: String = "/",
        secure: Bool = true,
        expirationDate: Double? = nil,
        name: String,
        value: String,
        httpOnly: Bool? = false
    ) {
        self.domain = domain
        self.path = path
        self.secure = secure
        self.expirationDate = expirationDate
        self.name = name
        self.value = value
        self.httpOnly = httpOnly
    }
}

/// Payload sent by the browser extension or izzvideo:// deep link to grab media.
public struct BrowserGrabRequest: Codable, Equatable, Sendable {
    public let url: String
    public let preset: FormatPreset?
    public let autoStart: Bool?
    public let source: String?
    public let browserName: String?
    public let cookies: [BrowserCookieItem]?
    public let referer: String?
    public let userAgent: String?
    public let pageTitle: String?
    public let fallbackStreams: [String]?

    public init(
        url: String,
        preset: FormatPreset? = nil,
        autoStart: Bool? = true,
        source: String? = nil,
        browserName: String? = nil,
        cookies: [BrowserCookieItem]? = nil,
        referer: String? = nil,
        userAgent: String? = nil,
        pageTitle: String? = nil,
        fallbackStreams: [String]? = nil
    ) {
        self.url = url
        self.preset = preset
        self.autoStart = autoStart
        self.source = source
        self.browserName = browserName
        self.cookies = cookies
        self.referer = referer
        self.userAgent = userAgent
        self.pageTitle = pageTitle
        self.fallbackStreams = fallbackStreams
    }
}

/// Download item queued when another browser grab arrives while a download is active.
public struct QueuedGrabRequest: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let url: String
    public let preset: FormatPreset
    public let sourceLabel: String
    public let extensionCookiesPath: String?
    public let extensionCookieCount: Int
    public let extensionBrowserName: String?
    public let referer: String?
    public let userAgent: String?
    public let pageTitle: String?
    public let fallbackStreams: [String]

    public init(
        id: UUID = UUID(),
        url: String,
        preset: FormatPreset,
        sourceLabel: String,
        extensionCookiesPath: String? = nil,
        extensionCookieCount: Int = 0,
        extensionBrowserName: String? = nil,
        referer: String? = nil,
        userAgent: String? = nil,
        pageTitle: String? = nil,
        fallbackStreams: [String] = []
    ) {
        self.id = id
        self.url = url
        self.preset = preset
        self.sourceLabel = sourceLabel
        self.extensionCookiesPath = extensionCookiesPath
        self.extensionCookieCount = extensionCookieCount
        self.extensionBrowserName = extensionBrowserName
        self.referer = referer
        self.userAgent = userAgent
        self.pageTitle = pageTitle
        self.fallbackStreams = fallbackStreams
    }
}

/// Health payload returned to the browser extension from GET /health.
public struct BridgeHealthResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let app: String
    public let version: String
    public let port: Int
    public let stage: String
    public let percent: Double
    public let activeURL: String?
    public let activeTitle: String?
    public let speedText: String?
    public let etaText: String?
    public let queueCount: Int
    public let ytDlpAvailable: Bool
    public let ffmpegAvailable: Bool
    public let supportsExtensionCookies: Bool

    public init(
        ok: Bool,
        app: String = "IZZ Video",
        version: String = "2.0.0",
        port: Int,
        stage: String,
        percent: Double,
        activeURL: String?,
        activeTitle: String? = nil,
        speedText: String? = nil,
        etaText: String? = nil,
        queueCount: Int,
        ytDlpAvailable: Bool,
        ffmpegAvailable: Bool,
        supportsExtensionCookies: Bool = true
    ) {
        self.ok = ok
        self.app = app
        self.version = version
        self.port = port
        self.stage = stage
        self.percent = percent
        self.activeURL = activeURL
        self.activeTitle = activeTitle
        self.speedText = speedText
        self.etaText = etaText
        self.queueCount = queueCount
        self.ytDlpAvailable = ytDlpAvailable
        self.ffmpegAvailable = ffmpegAvailable
        self.supportsExtensionCookies = supportsExtensionCookies
    }
}

/// Acknowledgement returned to the browser extension from POST /grab.
public struct BridgeGrabResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let accepted: Bool
    public let queued: Bool
    public let queuePosition: Int
    public let url: String
    public let preset: String
    public let cookiesSynced: Int
    public let message: String

    public init(
        ok: Bool,
        accepted: Bool,
        queued: Bool,
        queuePosition: Int,
        url: String,
        preset: String,
        cookiesSynced: Int,
        message: String
    ) {
        self.ok = ok
        self.accepted = accepted
        self.queued = queued
        self.queuePosition = queuePosition
        self.url = url
        self.preset = preset
        self.cookiesSynced = cookiesSynced
        self.message = message
    }
}

/// Parses and builds custom izzvideo:// (and legacy editsgrab://) deep-link URLs.
public enum IZZDeepLink {
    public static let scheme = "izzvideo"
    public static let supportedSchemes: Set<String> = ["izzvideo", "editsgrab"]

    public static func parse(_ deepLinkURL: URL) -> BrowserGrabRequest? {
        guard let components = URLComponents(url: deepLinkURL, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              supportedSchemes.contains(scheme) else {
            return nil
        }

        let host = components.host?.lowercased() ?? ""
        let path = components.path.lowercased()
        let isGrabRoute = host.isEmpty || host == "grab" || path == "/grab" || path.isEmpty
        guard isGrabRoute else { return nil }

        let items = components.queryItems ?? []
        func query(_ name: String) -> String? {
            items.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.value
        }

        guard let rawTarget = query("url") ?? query("u") else { return nil }
        let normalizedTarget = YTDLPParser.normalizedURLString(rawTarget)
        guard YTDLPParser.isValidSupportedURL(normalizedTarget) else { return nil }

        let preset = parsePreset(query("preset") ?? query("format"))
        let autoStart = parseBool(query("autostart") ?? query("auto"), defaultValue: true)
        let source = query("source") ?? "url-scheme"
        let browserName = query("browser")
        let referer = query("referer") ?? query("ref")
        let pageTitle = query("title")

        return BrowserGrabRequest(
            url: normalizedTarget,
            preset: preset,
            autoStart: autoStart,
            source: source,
            browserName: browserName,
            cookies: nil,
            referer: referer,
            userAgent: nil,
            pageTitle: pageTitle,
            fallbackStreams: nil
        )
    }

    public static func parsePreset(_ raw: String?) -> FormatPreset? {
        guard let token = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !token.isEmpty else {
            return nil
        }

        switch token {
        case "bestmp4", "best_mp4", "mp4", "premiere":
            return .bestMP4
        case "hd1080", "1080p", "1080", "fhd":
            return .hd1080
        case "maxquality", "max_quality", "4k", "best", "max":
            return .maxQuality
        case "proresmov", "prores", "mov":
            return .proResMOV
        case "audiowav", "audio_wav", "wav":
            return .audioWAV
        case "audioflac", "flac":
            return .audioFLAC
        case "audiomp3", "audio_mp3", "mp3":
            return .audioMP3
        case "audiom4a", "m4a", "aac":
            return .audioM4A
        default:
            return nil
        }
    }

    public static func makeURL(
        url targetURL: String,
        preset: FormatPreset? = nil,
        autoStart: Bool = true,
        source: String? = nil
    ) -> URL? {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "grab"
        var queryItems = [URLQueryItem(name: "url", value: targetURL)]
        if let preset {
            queryItems.append(URLQueryItem(name: "preset", value: preset.rawValue))
        }
        queryItems.append(URLQueryItem(name: "autostart", value: autoStart ? "1" : "0"))
        if let source, !source.isEmpty {
            queryItems.append(URLQueryItem(name: "source", value: source))
        }
        components.queryItems = queryItems
        return components.url
    }

    private static func parseBool(_ raw: String?, defaultValue: Bool) -> Bool {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !value.isEmpty else {
            return defaultValue
        }
        switch value {
        case "0", "false", "no", "off":
            return false
        case "1", "true", "yes", "on":
            return true
        default:
            return defaultValue
        }
    }
}

public typealias EditsGrabDeepLink = IZZDeepLink

/// Serializes browser extension cookies into sanitized Netscape cookies.txt format.
public enum NetscapeCookieWriter {
    public static func sanitizedField(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\t", with: "")
            .replacingOccurrences(of: "\0", with: "")
    }

    public static func format(cookies: [BrowserCookieItem]) -> (content: String, count: Int) {
        var lines: [String] = [
            "# Netscape HTTP Cookie File",
            "# Generated locally by IZZ Video Browser Integration",
            ""
        ]

        var count = 0
        for cookie in cookies {
            let domain = sanitizedField(cookie.domain).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = sanitizedField(cookie.name).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !domain.isEmpty, !name.isEmpty else { continue }

            let rawPath = sanitizedField(cookie.path)
            let path = rawPath.isEmpty ? "/" : rawPath
            let value = sanitizedField(cookie.value)
            let includeSubdomains = domain.hasPrefix(".") ? "TRUE" : "FALSE"
            let domainColumn = (cookie.httpOnly == true && !domain.hasPrefix("#HttpOnly_"))
                ? "#HttpOnly_\(domain)"
                : domain
            let secureFlag = cookie.secure ? "TRUE" : "FALSE"
            let expiryEpoch: Int
            if let exp = cookie.expirationDate, exp.isFinite, exp > 0 {
                expiryEpoch = Int(exp)
            } else {
                expiryEpoch = 0
            }

            lines.append([
                domainColumn,
                includeSubdomains,
                path,
                secureFlag,
                String(expiryEpoch),
                name,
                value
            ].joined(separator: "\t"))
            count += 1
        }

        return (lines.joined(separator: "\n") + "\n", count)
    }

    @discardableResult
    public static func write(cookies: [BrowserCookieItem], toFileURL fileURL: URL) throws -> Int {
        let formatted = format(cookies: cookies)
        let fm = FileManager.default
        let dirURL = fileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dirURL.path) {
            try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
        }
        try formatted.content.write(to: fileURL, atomically: true, encoding: .utf8)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        return formatted.count
    }
}

/// Restricts localhost bridge access strictly to browser extensions and direct loopback callers.
public enum LocalBridgeOriginPolicy {
    public static func isAllowedOrigin(_ rawOrigin: String?) -> Bool {
        guard let trimmed = rawOrigin?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return true
        }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased() else {
            return false
        }

        if scheme == "chrome-extension" || scheme == "moz-extension" || scheme == "safari-web-extension" {
            return !(components.host?.isEmpty ?? true)
        }

        if scheme == "http", let host = components.host?.lowercased() {
            return host == "127.0.0.1" || host == "localhost"
        }

        return false
    }
}
