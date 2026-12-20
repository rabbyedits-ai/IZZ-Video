import Foundation

public enum YTDLPParserError: LocalizedError, Equatable {
    case invalidJSON
    case missingVideoData

    public var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "Could not parse metadata response from yt-dlp."
        case .missingVideoData:
            return "No playable video information was found at that link."
        }
    }
}

public enum ParsedLineEvent: Equatable, Sendable {
    case outputFilePath(String)
    case streamDestination(path: String, isAudioHint: Bool)
    case progress(percent: Double, size: String?, speed: String?, eta: String?)
    case postProcess(stageLabel: String, destinationPath: String?)
    case alreadyDownloaded(path: String)
    case log(level: LogLevel, text: String)
}

public enum YTDLPParser {
    public static let outputPathMarker = "__IZZVIDEO_PATH__:"
    public static let legacyOutputPathMarker = "__EDITSGRAB_PATH__:"

    public static func isValidSupportedURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty,
              host.contains(".") else {
            return false
        }
        return true
    }

    public static func normalizedURLString(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func buildEnvironment(
        base: [String: String] = ProcessInfo.processInfo.environment,
        additionalBinDirectory: String? = nil
    ) -> [String: String] {
        var env = base
        var requiredPaths: [String] = []
        if let additionalBinDirectory, !additionalBinDirectory.isEmpty {
            requiredPaths.append(additionalBinDirectory)
        }
        requiredPaths.append(contentsOf: ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"])

        let existing = (env["PATH"] ?? "").split(separator: ":").map(String.init)
        var merged: [String] = []
        for path in requiredPaths where !merged.contains(path) {
            merged.append(path)
        }
        for path in existing where !path.isEmpty && !merged.contains(path) {
            merged.append(path)
        }
        env["PATH"] = merged.joined(separator: ":")
        env["PYTHONUNBUFFERED"] = "1"
        env["NO_COLOR"] = "1"
        return env
    }

    public static func buildInfoArguments(
        url: String,
        cookies: CookieBrowser,
        cookiesFilePath: String? = nil,
        ffmpegLocation: String = ToolPaths.defaultFfmpeg,
        referer: String? = nil,
        userAgent: String? = nil
    ) -> [String] {
        var args = [
            "--dump-single-json",
            "--no-playlist",
            "--no-warnings",
            "--color", "never",
            "--ffmpeg-location", ffmpegLocation
        ]
        appendCookieArguments(to: &args, cookies: cookies, cookiesFilePath: cookiesFilePath)
        appendRequestHeaderArguments(to: &args, referer: referer, userAgent: userAgent)
        args.append(contentsOf: ["--", normalizedURLString(url)])
        return args
    }

    public static func normalizeTimestamp(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased() == "inf" { return "inf" }

        // Allow plain seconds (e.g. "95") or MM:SS / HH:MM:SS
        if let totalSec = Double(trimmed), totalSec >= 0 {
            let secs = Int(totalSec.rounded())
            let h = secs / 3600
            let m = (secs % 3600) / 60
            let s = secs % 60
            return String(format: "%02d:%02d:%02d", h, m, s)
        }

        let parts = trimmed.split(separator: ":").map(String.init)
        guard (2...3).contains(parts.count), parts.allSatisfy({ Int($0) != nil && (Int($0) ?? -1) >= 0 }) else {
            return nil
        }
        if parts.count == 2 {
            let m = Int(parts[0]) ?? 0
            let s = Int(parts[1]) ?? 0
            return String(format: "00:%02d:%02d", m, s)
        }
        let h = Int(parts[0]) ?? 0
        let m = Int(parts[1]) ?? 0
        let s = Int(parts[2]) ?? 0
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    public static func formatTrimSection(start: String?, end: String?) -> String? {
        let startNorm = normalizeTimestamp(start)
        let endNorm = normalizeTimestamp(end)
        guard startNorm != nil || endNorm != nil else { return nil }
        let s = startNorm ?? "00:00:00"
        let e = endNorm ?? "inf"
        return "*\(s)-\(e)"
    }

    public static func buildDownloadArguments(
        url: String,
        preset: FormatPreset,
        cookies: CookieBrowser,
        cookiesFilePath: String? = nil,
        outputDirectory: String,
        ffmpegLocation: String = ToolPaths.defaultFfmpeg,
        referer: String? = nil,
        userAgent: String? = nil,
        pageTitleOverride: String? = nil,
        customization: DownloadCustomization = DownloadCustomization()
    ) -> [String] {
        var args = [
            "--no-playlist",
            "--newline",
            "--progress",
            "--color", "never",
            "--no-simulate",
            "--ffmpeg-location", ffmpegLocation
        ]

        let fragments = min(max(customization.concurrentFragments, 1), 16)
        if fragments > 1 {
            args.append(contentsOf: ["-N", "\(fragments)"])
        }

        appendCookieArguments(to: &args, cookies: cookies, cookiesFilePath: cookiesFilePath)
        appendRequestHeaderArguments(to: &args, referer: referer, userAgent: userAgent)
        args.append(contentsOf: preset.ytDlpArguments)

        if customization.trimEnabled,
           let section = formatTrimSection(start: customization.trimStart, end: customization.trimEnd) {
            args.append(contentsOf: ["--download-sections", section])
            if customization.forceKeyframeCut {
                args.append("--force-keyframes-at-cuts")
            }
        }

        if !preset.isAudioOnly {
            args.append(contentsOf: customization.sponsorBlock.ytDlpArguments)
            args.append(contentsOf: customization.subtitles.ytDlpArguments)
            if customization.embedChapters {
                args.append("--embed-chapters")
            }
        }

        if customization.embedMetadata {
            args.append("--embed-metadata")
        }

        if customization.alsoSaveThumbnail {
            args.append(contentsOf: ["--write-thumbnail", "--convert-thumbnails", "jpg"])
        }

        let template: String
        if isDirectStreamOrOpaqueMediaURL(url),
           let safeTitle = sanitizedOutputFilename(pageTitleOverride) {
            template = "\(safeTitle) - %(id).24B.%(ext)s"
        } else {
            template = customization.filenameTemplatePreset.templateString(
                customTemplate: customization.customFilenameTemplate
            )
        }

        args.append(contentsOf: [
            "-P", outputDirectory,
            "-o", template,
            "--print", "after_move:\(outputPathMarker)%(filepath)s",
            "--",
            normalizedURLString(url)
        ])
        return args
    }

    public static func sanitizeHeaderValue(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    public static func sanitizedOutputFilename(_ rawTitle: String?) -> String? {
        guard let rawTitle else { return nil }
        let invalidChars = CharacterSet(charactersIn: "/\\:?*\"<>|%\r\n\t\0")
        let replaced = rawTitle.unicodeScalars.map { invalidChars.contains($0) ? " " : String($0) }.joined()
        let collapsed = replaced
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        guard !collapsed.isEmpty else { return nil }
        return String(collapsed.prefix(120))
    }

    public static func isDirectStreamOrOpaqueMediaURL(_ rawURL: String) -> Bool {
        guard let url = URL(string: normalizedURLString(rawURL)) else { return false }
        let ext = url.pathExtension.lowercased()
        if ["m3u8", "mpd", "mp4", "m4v", "webm", "mov", "mkv", "mp3", "m4a", "wav", "flac"].contains(ext) {
            return true
        }
        let last = url.lastPathComponent.lowercased()
        return ["master", "index", "playlist", "manifest"].contains(last)
    }

    private static func appendRequestHeaderArguments(
        to args: inout [String],
        referer: String?,
        userAgent: String?
    ) {
        if let cleanReferer = sanitizeHeaderValue(referer), isValidSupportedURL(cleanReferer) {
            args.append(contentsOf: ["--referer", cleanReferer])
        }
        if let cleanUA = sanitizeHeaderValue(userAgent) {
            args.append(contentsOf: ["--user-agent", cleanUA])
        }
    }

    private static func appendCookieArguments(
        to args: inout [String],
        cookies: CookieBrowser,
        cookiesFilePath: String?
    ) {
        switch cookies {
        case .chrome, .firefox, .safari:
            if let browser = cookies.cliValue {
                args.append(contentsOf: ["--cookies-from-browser", browser])
            }
        case .cookiesFile:
            if let path = cookiesFilePath?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty {
                args.append(contentsOf: ["--cookies", path])
            }
        case .none:
            break
        }
    }

    public static func shellCommandPreview(executable: String, arguments: [String]) -> String {
        ([executable] + arguments).map { arg in
            if arg.contains(" ") || arg.contains("[") || arg.contains("]") || arg.contains("%") || arg.contains("(") || arg.contains("*") {
                return "\"\(arg)\""
            }
            return arg
        }.joined(separator: " ")
    }

    public static func parseMetadata(from jsonData: Data) throws -> VideoMetadata {
        guard let root = try JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw YTDLPParserError.invalidJSON
        }

        let target: [String: Any]
        if let title = root["title"] as? String, !title.isEmpty, root["entries"] == nil {
            target = root
        } else if let entries = root["entries"] as? [[String: Any]], let first = entries.first {
            target = first
        } else if root["title"] != nil || root["id"] != nil {
            target = root
        } else {
            throw YTDLPParserError.missingVideoData
        }

        let id = (target["id"] as? String) ?? (root["id"] as? String) ?? UUID().uuidString
        let rawTitle = (target["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Untitled Video"

        let durationSeconds: Double? = {
            if let d = target["duration"] as? Double { return d }
            if let i = target["duration"] as? Int { return Double(i) }
            if let d = root["duration"] as? Double { return d }
            if let i = root["duration"] as? Int { return Double(i) }
            return nil
        }()

        let durationString = (target["duration_string"] as? String) ?? (root["duration_string"] as? String)
        let isLive = (target["is_live"] as? Bool) ?? (root["is_live"] as? Bool) ?? false
        let durationDisplay = formatDuration(seconds: durationSeconds, fallbackString: durationString, isLive: isLive)

        let thumbnailURL: URL? = {
            if let thumb = target["thumbnail"] as? String, let url = URL(string: thumb) {
                return url
            }
            if let thumbs = target["thumbnails"] as? [[String: Any]] {
                for item in thumbs.reversed() {
                    if let urlStr = item["url"] as? String, let url = URL(string: urlStr) {
                        return url
                    }
                }
            }
            if let thumb = root["thumbnail"] as? String, let url = URL(string: thumb) {
                return url
            }
            return nil
        }()

        let uploader = [
            target["uploader"] as? String,
            target["channel"] as? String,
            target["uploader_id"] as? String,
            root["uploader"] as? String
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .first { !$0.isEmpty }

        let rawExtractor = (target["extractor_key"] as? String)
            ?? (root["extractor_key"] as? String)
            ?? (target["extractor"] as? String)
            ?? "Video"
        let platform = normalizePlatformName(rawExtractor)

        let streamStats = extractStreamDetails(from: target)
        let uploadDateDisplay = formatUploadDate(target["upload_date"] as? String ?? root["upload_date"] as? String)
        let chapterCount = (target["chapters"] as? [[String: Any]])?.count
            ?? (root["chapters"] as? [[String: Any]])?.count
            ?? 0

        var subLangs: [String] = []
        if let subs = target["subtitles"] as? [String: Any] {
            subLangs = subs.keys.filter { $0 != "live_chat" }.sorted()
        } else if let autoSubs = target["automatic_captions"] as? [String: Any] {
            let preferred = ["en", "en-orig", "bn"]
            subLangs = preferred.filter { autoSubs[$0] != nil }
        }

        let webpageURL = (target["webpage_url"] as? String)
            ?? (root["webpage_url"] as? String)
            ?? ""

        return VideoMetadata(
            id: id,
            title: title,
            durationSeconds: durationSeconds,
            durationDisplay: durationDisplay,
            thumbnailURL: thumbnailURL,
            uploader: uploader,
            platform: platform,
            resolutionLabel: streamStats.resolutionLabel,
            maxHeight: streamStats.maxHeight,
            fps: streamStats.fps,
            videoCodec: streamStats.videoCodec,
            audioCodec: streamStats.audioCodec,
            estimatedFilesizeText: streamStats.estimatedFilesizeText,
            uploadDateDisplay: uploadDateDisplay,
            chapterCount: chapterCount,
            subtitleLanguages: Array(subLangs.prefix(6)),
            availableResolutions: streamStats.availableResolutions,
            webpageURL: webpageURL,
            isLive: isLive
        )
    }

    public static func formatDuration(seconds: Double?, fallbackString: String?, isLive: Bool) -> String {
        if isLive {
            return "LIVE"
        }
        if let seconds, seconds >= 0 {
            let total = Int(seconds.rounded())
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            let secs = total % 60
            if hours > 0 {
                return String(format: "%d:%02d:%02d", hours, minutes, secs)
            }
            return String(format: "%d:%02d", minutes, secs)
        }
        if let fallback = fallbackString?.trimmingCharacters(in: .whitespacesAndNewlines), !fallback.isEmpty {
            if let pureSeconds = Double(fallback) {
                return formatDuration(seconds: pureSeconds, fallbackString: nil, isLive: false)
            }
            return fallback
        }
        return "--:--"
    }

    private static func formatUploadDate(_ yyyymmdd: String?) -> String? {
        guard let yyyymmdd, yyyymmdd.count == 8,
              let y = Int(yyyymmdd.prefix(4)),
              let m = Int(yyyymmdd.dropFirst(4).prefix(2)),
              let d = Int(yyyymmdd.dropFirst(6).prefix(2)) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        guard let date = Calendar(identifier: .gregorian).date(from: comps) else { return nil }
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        return df.string(from: date)
    }

    public static func normalizePlatformName(_ extractor: String) -> String {
        let lower = extractor.lowercased()
        if lower.contains("youtube") { return "YouTube" }
        if lower.contains("instagram") { return "Instagram" }
        if lower.contains("facebook") || lower == "fb" { return "Facebook" }
        if lower.contains("twitter") || lower == "x" { return "X / Twitter" }
        if lower.contains("tiktok") { return "TikTok" }
        if lower.contains("vimeo") { return "Vimeo" }
        return extractor
    }

    private struct StreamDetails {
        let resolutionLabel: String?
        let maxHeight: Int?
        let fps: Double?
        let videoCodec: String?
        let audioCodec: String?
        let estimatedFilesizeText: String?
        let availableResolutions: [String]
    }

    private static func extractStreamDetails(from dict: [String: Any]) -> StreamDetails {
        var maxHeight = dict["height"] as? Int ?? 0
        var maxFps = (dict["fps"] as? Double) ?? (dict["fps"] as? Int).map(Double.init)
        var bestVideoCodec = cleanCodecName(dict["vcodec"] as? String)
        var bestAudioCodec = cleanCodecName(dict["acodec"] as? String)
        var bestFilesize: Int64 = (dict["filesize"] as? Int64)
            ?? (dict["filesize_approx"] as? Int64)
            ?? (dict["filesize"] as? Int).map(Int64.init)
            ?? (dict["filesize_approx"] as? Int).map(Int64.init)
            ?? 0
        var seenHeights = Set<Int>()
        if maxHeight > 0 { seenHeights.insert(maxHeight) }

        let formatLists: [[String: Any]] = (dict["formats"] as? [[String: Any]])
            ?? (dict["requested_formats"] as? [[String: Any]])
            ?? []

        for format in formatLists {
            let vcodec = format["vcodec"] as? String
            let acodec = format["acodec"] as? String
            let hasVideo = vcodec != nil && vcodec != "none"
            let hasAudio = acodec != nil && acodec != "none"

            if hasVideo, let h = format["height"] as? Int, h > 0 {
                seenHeights.insert(h)
                if h >= maxHeight {
                    if h > maxHeight {
                        maxHeight = h
                        bestVideoCodec = cleanCodecName(vcodec) ?? bestVideoCodec
                    }
                    if let fps = (format["fps"] as? Double) ?? (format["fps"] as? Int).map(Double.init) {
                        maxFps = max(maxFps ?? 0, fps)
                    }
                    let size = (format["filesize"] as? Int64)
                        ?? (format["filesize_approx"] as? Int64)
                        ?? (format["filesize"] as? Int).map(Int64.init)
                        ?? (format["filesize_approx"] as? Int).map(Int64.init)
                        ?? 0
                    if size > bestFilesize { bestFilesize = size }
                }
            }
            if hasAudio && bestAudioCodec == nil {
                bestAudioCodec = cleanCodecName(acodec)
            }
        }

        let resLabel: String? = {
            guard maxHeight > 0 else { return nil }
            if maxHeight >= 4320 { return "8K (\(maxHeight)p)" }
            if maxHeight >= 2160 { return "4K (\(maxHeight)p)" }
            if maxHeight >= 1440 { return "1440p QHD" }
            if maxHeight >= 1080 { return "1080p HD" }
            if maxHeight >= 720 { return "720p HD" }
            return "\(maxHeight)p"
        }()

        let availableResolutions = seenHeights
            .sorted(by: >)
            .prefix(5)
            .map { h -> String in
                if h >= 4320 { return "8K" }
                if h >= 2160 { return "4K" }
                return "\(h)p"
            }

        let sizeText: String? = bestFilesize > 0
            ? ByteCountFormatter.string(fromByteCount: bestFilesize, countStyle: .file)
            : nil

        return StreamDetails(
            resolutionLabel: resLabel,
            maxHeight: maxHeight > 0 ? maxHeight : nil,
            fps: maxFps,
            videoCodec: bestVideoCodec,
            audioCodec: bestAudioCodec,
            estimatedFilesizeText: sizeText,
            availableResolutions: availableResolutions
        )
    }

    private static func cleanCodecName(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty, raw != "none" else { return nil }
        if raw.hasPrefix("avc1") || raw.contains("h264") { return "H.264" }
        if raw.hasPrefix("hev1") || raw.hasPrefix("hvc1") || raw.contains("hevc") { return "H.265" }
        if raw.hasPrefix("vp9") || raw.hasPrefix("vp09") { return "VP9" }
        if raw.hasPrefix("av01") || raw.hasPrefix("av1") { return "AV1" }
        if raw.hasPrefix("mp4a") || raw.contains("aac") { return "AAC" }
        if raw.contains("opus") { return "Opus" }
        return raw.uppercased()
    }

    public static func parseLine(_ rawLine: String) -> ParsedLineEvent {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix(outputPathMarker) {
            let path = String(line.dropFirst(outputPathMarker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return .outputFilePath(path)
        }
        if line.hasPrefix(legacyOutputPathMarker) {
            let path = String(line.dropFirst(legacyOutputPathMarker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return .outputFilePath(path)
        }

        if line.hasPrefix("[download]") {
            if let parsed = parseProgressLine(line) {
                return parsed
            }
            if let range = line.range(of: "[download] Destination: ") {
                let path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = path.lowercased()
                let isAudio = lower.hasSuffix(".m4a") || (lower.hasSuffix(".webm") && lower.contains(".f251"))
                    || lower.hasSuffix(".mp3") || lower.hasSuffix(".wav") || lower.hasSuffix(".flac")
                    || lower.hasSuffix(".opus") || lower.hasSuffix(".aac") || lower.contains(".f140.")
                return .streamDestination(path: path, isAudioHint: isAudio)
            }
            if let suffixRange = line.range(of: " has already been downloaded") {
                let prefix = "[download] "
                if line.hasPrefix(prefix) {
                    let start = line.index(line.startIndex, offsetBy: prefix.count)
                    let path = String(line[start..<suffixRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    return .alreadyDownloaded(path: path)
                }
            }
        }

        if let mergeRange = line.range(of: "[Merger] Merging formats into \"") {
            var path = String(line[mergeRange.upperBound...])
            if path.hasSuffix("\"") { path.removeLast() }
            return .postProcess(stageLabel: "Merging video & audio into MP4…", destinationPath: path)
        }

        if let extractRange = line.range(of: "[ExtractAudio] Destination: ") {
            let path = String(line[extractRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return .postProcess(stageLabel: "Extracting audio with ffmpeg…", destinationPath: path)
        }

        if let convertRange = line.range(of: "[VideoConvertor] Converting video from") {
            _ = convertRange
            return .postProcess(stageLabel: "Transcoding ProRes / MOV master…", destinationPath: nil)
        }

        if line.hasPrefix("[SponsorBlock]") {
            return .postProcess(stageLabel: "Applying SponsorBlock cuts…", destinationPath: nil)
        }

        if line.hasPrefix("[EmbedSubtitle]") {
            return .postProcess(stageLabel: "Embedding subtitles…", destinationPath: nil)
        }

        if line.hasPrefix("[ThumbnailsConvertor]") {
            return .postProcess(stageLabel: "Saving JPG thumbnail…", destinationPath: nil)
        }

        if line.hasPrefix("[Fixup") || line.hasPrefix("[VideoRemuxer]") || line.hasPrefix("[Metadata]") || line.hasPrefix("[ffmpeg]") {
            return .postProcess(stageLabel: "Finalizing output file…", destinationPath: nil)
        }

        if line.hasPrefix("ERROR:") || line.contains("ERROR:") {
            return .log(level: .error, text: line)
        }
        if line.hasPrefix("WARNING:") || line.contains("WARNING:") {
            return .log(level: .warning, text: line)
        }

        return .log(level: .info, text: line)
    }

    private static func parseProgressLine(_ line: String) -> ParsedLineEvent? {
        let fullPattern = #"^\[download\]\s+(\d+(?:\.\d+)?)%\s+of\s+~?\s*([^\s]+)\s+at\s+([^\s]+)\s+ETA\s+([^\s]+)"#
        if let match = firstMatch(pattern: fullPattern, in: line), match.count == 5,
           let percent = Double(match[1]) {
            return .progress(
                percent: percent,
                size: match[2],
                speed: match[3] == "Unknown" ? nil : match[3],
                eta: match[4] == "Unknown" ? nil : match[4]
            )
        }

        let completePattern = #"^\[download\]\s+(\d+(?:\.\d+)?)%\s+of\s+~?\s*([^\s]+)\s+in\s+([^\s]+)(?:\s+at\s+([^\s]+))?"#
        if let match = firstMatch(pattern: completePattern, in: line), match.count >= 4,
           let percent = Double(match[1]) {
            let speed = match.count >= 5 && !match[4].isEmpty ? match[4] : nil
            return .progress(
                percent: percent,
                size: match[2],
                speed: speed,
                eta: "00:00"
            )
        }

        let minimalPattern = #"^\[download\]\s+(\d+(?:\.\d+)?)%"#
        if let match = firstMatch(pattern: minimalPattern, in: line), match.count >= 2,
           let percent = Double(match[1]) {
            return .progress(percent: percent, size: nil, speed: nil, eta: nil)
        }

        return nil
    }

    private static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let result = regex.firstMatch(in: text, range: range) else { return nil }
        return (0..<result.numberOfRanges).map { idx in
            let r = result.range(at: idx)
            guard r.location != NSNotFound, let swiftRange = Range(r, in: text) else {
                return ""
            }
            return String(text[swiftRange])
        }
    }

    public static func isLocalCookieAccessError(_ lines: [String]) -> Bool {
        let lower = lines.joined(separator: "\n").lowercased()
        if lower.contains("could not find") && lower.contains("cookies database") {
            return true
        }
        if lower.contains("cookies.binarycookies")
            || lower.contains("operation not permitted")
            || lower.contains("permission denied")
            || lower.contains("chrome safe storage")
            || (lower.contains("could not copy") && lower.contains("cookie"))
            || lower.contains("could not decrypt")
            || lower.contains("keychain") {
            return true
        }
        return false
    }

    public static func isBotCheckOrAuthError(_ lines: [String]) -> Bool {
        let lower = lines.joined(separator: "\n").lowercased()
        return lower.contains("confirm you’re not a bot")
            || lower.contains("confirm you're not a bot")
            || lower.contains("sign in to confirm")
            || lower.contains("redirected to the login page")
            || lower.contains("exceeded the rate-limit")
            || lower.contains("instagram api is not granting access")
            || lower.contains("use --cookies-from-browser or --cookies")
            || lower.contains("private video")
            || lower.contains("login required")
    }

    public static func isExtractorFallbackEligibleError(_ lines: [String]) -> Bool {
        let lower = lines.joined(separator: "\n").lowercased()
        return lower.contains("unsupported url")
            || lower.contains("no video formats found")
            || lower.contains("unable to extract")
            || lower.contains("requested format is not available")
    }

    public static func isDRMProtectionError(_ lines: [String]) -> Bool {
        let lower = lines.joined(separator: "\n").lowercased()
        return lower.contains("this video is drm protected")
            || lower.contains("drm protected")
            || lower.contains("widevine")
            || lower.contains("fairplay")
    }

    public static func friendlyErrorMessage(
        from lines: [String],
        exitCode: Int32,
        requestedBrowserName: String = "Chrome",
        usedDirectFallback: Bool = false
    ) -> String {
        let joined = lines.joined(separator: "\n")
        let lower = joined.lowercased()

        let isInstagramAuth = lower.contains("[instagram]")
            || lower.contains("redirected to the login page")
            || lower.contains("exceeded the rate-limit")
            || lower.contains("instagram api is not granting access")

        if usedDirectFallback && isBotCheckOrAuthError(lines) {
            if isInstagramAuth {
                return "Instagram blocked anonymous access (login/rate-limit), and \(requestedBrowserName) cookies couldn't be read by macOS. Grant Full Disk Access in Privacy Settings or import a cookies.txt file."
            }
            return "YouTube asked for bot verification, and \(requestedBrowserName) cookies could not be accessed on this Mac. Grant Full Disk Access in Privacy Settings or import a cookies.txt file."
        }
        if isInstagramAuth {
            return "Instagram requires logged-in cookies (anonymous rate limit). Grant Full Disk Access for \(requestedBrowserName) in Privacy Settings or import a cookies.txt file."
        }
        if lower.contains("confirm you’re not a bot") || lower.contains("confirm you're not a bot") {
            return "YouTube requested bot verification. Select a signed-in browser (with Full Disk Access) or import a cookies.txt file."
        }
        if lower.contains("cookies.binarycookies") || (lower.contains("safari") && lower.contains("operation not permitted")) {
            return "Safari cookies require Full Disk Access in Privacy Settings, or switch to cookies.txt / None."
        }
        if lower.contains("keychain") || lower.contains("chrome safe storage") || lower.contains("could not decrypt") {
            return "macOS denied browser cookie decryption in Keychain. Click 'Always Allow' when prompted, or import a cookies.txt file."
        }
        if lower.contains("could not find") && lower.contains("cookies") {
            return "Selected browser cookie profile was not found. Grant Full Disk Access in Privacy Settings or import a cookies.txt file."
        }
        if isDRMProtectionError(lines) {
            return "This video uses DRM encryption (Widevine/FairPlay), which cannot be downloaded. Non-DRM web videos, HLS (.m3u8), and MP4 streams are supported."
        }
        if lower.contains("unsupported url") {
            return "No downloadable video was found directly on that URL. Open the page in your browser with the IZZ Video extension, play the video for 1 second, and click Connect Video."
        }
        if lower.contains("video unavailable") || lower.contains("private video") {
            return "Video is unavailable or private. Use logged-in browser cookies or import a cookies.txt file."
        }

        if let errorLine = lines.reversed().first(where: { $0.contains("ERROR:") }) {
            if let range = errorLine.range(of: "ERROR:") {
                let cleaned = String(errorLine[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty { return cleaned }
            }
            return errorLine
        }

        return "yt-dlp exited with status code \(exitCode). Open Logs below for details."
    }
}
