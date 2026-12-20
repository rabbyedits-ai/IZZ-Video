import Foundation

public enum AppThemeMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case signalGlass
    case appleGlass
    case oledBlack

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .signalGlass: return "IZZ Signal Glass"
        case .appleGlass: return "Apple Liquid Glass"
        case .oledBlack: return "IZZ Pure OLED"
        }
    }

    public var subtitle: String {
        switch self {
        case .signalGlass: return "Signal Orange + Frosted Glass"
        case .appleGlass: return "Clean Translucent macOS Glass"
        case .oledBlack: return "Solid Pitch Black Studio"
        }
    }
}

public enum AppRunMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case windowAndMenuBar
    case menuBarOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .windowAndMenuBar: return "App + Menu Bar"
        case .menuBarOnly: return "Menu Bar Only"
        }
    }

    public var helperText: String {
        switch self {
        case .windowAndMenuBar:
            return "Shows Dock icon, main window, and Menu Bar monitor"
        case .menuBarOnly:
            return "Lives cleanly in the top Menu Bar with no Dock icon"
        }
    }
}

public enum FolderRoutingCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case video4K
    case video1080p
    case generalVideo
    case audio
    case thumbnails

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .video4K: return "4K / Ultra HD"
        case .video1080p: return "1080p Full HD"
        case .generalVideo: return "General Video"
        case .audio: return "Audio (WAV / MP3 / FLAC)"
        case .thumbnails: return "Thumbnails"
        }
    }

    public var shortTag: String {
        switch self {
        case .video4K: return "4K Folder"
        case .video1080p: return "1080p Folder"
        case .generalVideo: return "Video Folder"
        case .audio: return "Audio Folder"
        case .thumbnails: return "Thumbnails"
        }
    }

    public var subfolderName: String {
        switch self {
        case .video4K: return "4K Videos"
        case .video1080p: return "1080p Videos"
        case .generalVideo: return "Videos"
        case .audio: return "Audio"
        case .thumbnails: return "Thumbnails"
        }
    }

    public var systemImage: String {
        switch self {
        case .video4K: return "4k.tv"
        case .video1080p: return "sparkles.tv"
        case .generalVideo: return "film"
        case .audio: return "waveform"
        case .thumbnails: return "photo"
        }
    }
}

public struct FolderRoutingConfig: Equatable, Codable, Sendable {
    public var smartRoutingEnabled: Bool
    public var defaultFolder: String
    public var folder4K: String
    public var folder1080p: String
    public var folderGeneralVideo: String
    public var folderAudio: String
    public var folderThumbnails: String

    public init(
        smartRoutingEnabled: Bool = true,
        defaultFolder: String,
        folder4K: String = "",
        folder1080p: String = "",
        folderGeneralVideo: String = "",
        folderAudio: String = "",
        folderThumbnails: String = ""
    ) {
        self.smartRoutingEnabled = smartRoutingEnabled
        self.defaultFolder = defaultFolder
        self.folder4K = folder4K
        self.folder1080p = folder1080p
        self.folderGeneralVideo = folderGeneralVideo
        self.folderAudio = folderAudio
        self.folderThumbnails = folderThumbnails
    }

    public func customPath(for category: FolderRoutingCategory) -> String {
        switch category {
        case .video4K: return folder4K
        case .video1080p: return folder1080p
        case .generalVideo: return folderGeneralVideo
        case .audio: return folderAudio
        case .thumbnails: return folderThumbnails
        }
    }

    public mutating func setCustomPath(_ path: String, for category: FolderRoutingCategory) {
        let cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines)
        switch category {
        case .video4K: folder4K = cleaned
        case .video1080p: folder1080p = cleaned
        case .generalVideo: folderGeneralVideo = cleaned
        case .audio: folderAudio = cleaned
        case .thumbnails: folderThumbnails = cleaned
        }
    }

    public func targetCategory(for preset: FormatPreset, metadata: VideoMetadata?) -> FolderRoutingCategory {
        if preset.isAudioOnly {
            return .audio
        }
        let maxHeight = metadata?.maxHeight ?? 0
        if preset == .maxQuality || (preset != .hd1080 && maxHeight >= 2160) {
            return .video4K
        }
        if preset == .hd1080 || (maxHeight >= 1080 && maxHeight < 2160) {
            return .video1080p
        }
        return .generalVideo
    }

    public func resolvedDestination(for preset: FormatPreset, metadata: VideoMetadata?) -> (category: FolderRoutingCategory, path: String, isCustomRoute: Bool) {
        let category = targetCategory(for: preset, metadata: metadata)
        guard smartRoutingEnabled else {
            return (category, defaultFolder, false)
        }
        let candidate = customPath(for: category).trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.isEmpty {
            return (category, candidate, true)
        }
        return (category, defaultFolder, false)
    }

    public func resolvedThumbnailDirectory(fallbackVideoPath: String? = nil) -> String {
        if smartRoutingEnabled {
            let thumb = folderThumbnails.trimmingCharacters(in: .whitespacesAndNewlines)
            if !thumb.isEmpty {
                return thumb
            }
        }
        if let fallbackVideoPath, !fallbackVideoPath.isEmpty {
            return fallbackVideoPath
        }
        return defaultFolder
    }
}

public enum FormatPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case bestMP4
    case hd1080
    case maxQuality
    case proResMOV
    case audioWAV
    case audioFLAC
    case audioMP3
    case audioM4A

    public var id: String { rawValue }

    public var isAudioOnly: Bool {
        switch self {
        case .audioWAV, .audioFLAC, .audioMP3, .audioM4A:
            return true
        case .bestMP4, .hd1080, .maxQuality, .proResMOV:
            return false
        }
    }

    public var title: String {
        switch self {
        case .bestMP4:
            return "Best MP4 (H.264 Ready)"
        case .hd1080:
            return "1080p Full HD (NLE)"
        case .maxQuality:
            return "4K / Max Ultra HD"
        case .proResMOV:
            return "Apple ProRes 422 (.mov)"
        case .audioWAV:
            return "Audio WAV (Lossless)"
        case .audioFLAC:
            return "Audio FLAC (Lossless)"
        case .audioMP3:
            return "Audio MP3 (320k V0)"
        case .audioM4A:
            return "Audio M4A (AAC)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .bestMP4: return "Best MP4"
        case .hd1080: return "1080p HD"
        case .maxQuality: return "4K Max"
        case .proResMOV: return "ProRes"
        case .audioWAV: return "WAV"
        case .audioFLAC: return "FLAC"
        case .audioMP3: return "MP3"
        case .audioM4A: return "M4A"
        }
    }

    public var badgeText: String {
        switch self {
        case .bestMP4: return "H.264 + AAC"
        case .hd1080: return "1080P MP4"
        case .maxQuality: return "4K / 8K MP4"
        case .proResMOV: return "PRORES .MOV"
        case .audioWAV: return "PCM WAV"
        case .audioFLAC: return "LOSSLESS"
        case .audioMP3: return "MP3 V0"
        case .audioM4A: return "M4A AAC"
        }
    }

    public var subtitle: String {
        switch self {
        case .bestMP4:
            return "Prefers H.264 MP4 + M4A for zero-stutter Premiere / Resolve timelines"
        case .hd1080:
            return "Clean 1080p MP4 — routes automatically to your 1080p folder"
        case .maxQuality:
            return "Highest 4K/8K video+audio — routes to your 4K folder"
        case .proResMOV:
            return "Transcodes to Apple ProRes 422 MOV + PCM audio for pro editing"
        case .audioWAV:
            return "Uncompressed studio PCM WAV — routes to your Audio folder"
        case .audioFLAC:
            return "Lossless compressed FLAC audio — routes to your Audio folder"
        case .audioMP3:
            return "High-quality V0 MP3 — routes to your Audio folder"
        case .audioM4A:
            return "Native AAC M4A audio — routes to your Audio folder"
        }
    }

    public var systemImage: String {
        switch self {
        case .bestMP4: return "film.stack"
        case .hd1080: return "sparkles.tv"
        case .maxQuality: return "4k.tv"
        case .proResMOV: return "movieclapper"
        case .audioWAV: return "waveform"
        case .audioFLAC: return "hifispeaker"
        case .audioMP3: return "music.note"
        case .audioM4A: return "music.quarternote.3"
        }
    }

    public static var primaryQuickPresets: [FormatPreset] {
        [.bestMP4, .hd1080, .maxQuality, .proResMOV, .audioWAV, .audioMP3]
    }

    public var ytDlpArguments: [String] {
        switch self {
        case .bestMP4:
            return [
                "-f", "bestvideo[vcodec^=avc][ext=mp4]+bestaudio[ext=m4a]/bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best",
                "--merge-output-format", "mp4"
            ]
        case .hd1080:
            return [
                "-S", "res:1080,ext:mp4:m4a",
                "-f", "bestvideo[height<=1080]+bestaudio/best[height<=1080]/best",
                "--merge-output-format", "mp4"
            ]
        case .maxQuality:
            return [
                "-f", "bestvideo+bestaudio/best",
                "--merge-output-format", "mp4"
            ]
        case .proResMOV:
            return [
                "-f", "bestvideo+bestaudio/best",
                "--recode-video", "mov",
                "--postprocessor-args", "VideoConvertor:-c:v prores_ks -profile:v 2 -pix_fmt yuv422p10le -c:a pcm_s16le"
            ]
        case .audioWAV:
            return ["-x", "--audio-format", "wav"]
        case .audioFLAC:
            return ["-x", "--audio-format", "flac"]
        case .audioMP3:
            return ["-x", "--audio-format", "mp3", "--audio-quality", "0"]
        case .audioM4A:
            return ["-x", "--audio-format", "m4a"]
        }
    }
}

public enum SponsorBlockMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case off
    case markChapters
    case removeSponsors
    case removeAllNonContent

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .markChapters: return "Mark Chapters"
        case .removeSponsors: return "Skip Sponsors"
        case .removeAllNonContent: return "Strip All (Sponsor/Intro/Outro)"
        }
    }

    public var ytDlpArguments: [String] {
        switch self {
        case .off:
            return []
        case .markChapters:
            return ["--sponsorblock-mark", "all"]
        case .removeSponsors:
            return ["--sponsorblock-remove", "sponsor"]
        case .removeAllNonContent:
            return ["--sponsorblock-remove", "sponsor,intro,outro,selfpromo"]
        }
    }
}

public enum SubtitleMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case off
    case embedSRT
    case saveExternalSRT

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .embedSRT: return "Embed Subtitles"
        case .saveExternalSRT: return "Save .srt File"
        }
    }

    public var ytDlpArguments: [String] {
        switch self {
        case .off:
            return []
        case .embedSRT:
            return ["--write-subs", "--write-auto-subs", "--sub-langs", "en.*,bn.*", "--sub-format", "srt/best", "--embed-subs"]
        case .saveExternalSRT:
            return ["--write-subs", "--write-auto-subs", "--sub-langs", "en.*,bn.*", "--convert-subs", "srt"]
        }
    }
}

public enum FilenameTemplatePreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case titleDefault
    case channelTitle
    case dateTitleRes
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .titleDefault: return "Title (Default)"
        case .channelTitle: return "Channel - Title"
        case .dateTitleRes: return "Date - Title [Resolution]"
        case .custom: return "Custom Template"
        }
    }

    public func templateString(customTemplate: String) -> String {
        switch self {
        case .titleDefault:
            return "%(title).200B.%(ext)s"
        case .channelTitle:
            return "%(uploader,channel|Creator)s - %(title).160B.%(ext)s"
        case .dateTitleRes:
            return "%(upload_date>%Y-%m-%d|NA)s - %(title).140B [%(resolution,height|Best)s].%(ext)s"
        case .custom:
            let cleaned = customTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? "%(title).200B.%(ext)s" : cleaned
        }
    }
}

public struct DownloadCustomization: Equatable, Codable, Sendable {
    public var trimEnabled: Bool
    public var trimStart: String
    public var trimEnd: String
    public var forceKeyframeCut: Bool
    public var sponsorBlock: SponsorBlockMode
    public var subtitles: SubtitleMode
    public var embedChapters: Bool
    public var embedMetadata: Bool
    public var alsoSaveThumbnail: Bool
    public var concurrentFragments: Int
    public var filenameTemplatePreset: FilenameTemplatePreset
    public var customFilenameTemplate: String

    public init(
        trimEnabled: Bool = false,
        trimStart: String = "",
        trimEnd: String = "",
        forceKeyframeCut: Bool = false,
        sponsorBlock: SponsorBlockMode = .off,
        subtitles: SubtitleMode = .off,
        embedChapters: Bool = true,
        embedMetadata: Bool = true,
        alsoSaveThumbnail: Bool = false,
        concurrentFragments: Int = 4,
        filenameTemplatePreset: FilenameTemplatePreset = .titleDefault,
        customFilenameTemplate: String = "%(title).180B [%(height|Best)sp].%(ext)s"
    ) {
        self.trimEnabled = trimEnabled
        self.trimStart = trimStart
        self.trimEnd = trimEnd
        self.forceKeyframeCut = forceKeyframeCut
        self.sponsorBlock = sponsorBlock
        self.subtitles = subtitles
        self.embedChapters = embedChapters
        self.embedMetadata = embedMetadata
        self.alsoSaveThumbnail = alsoSaveThumbnail
        self.concurrentFragments = min(max(concurrentFragments, 1), 16)
        self.filenameTemplatePreset = filenameTemplatePreset
        self.customFilenameTemplate = customFilenameTemplate
    }
}

public enum CookieBrowser: String, CaseIterable, Identifiable, Codable, Sendable {
    case chrome
    case firefox
    case safari
    case cookiesFile
    case none

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .chrome: return "Chrome"
        case .firefox: return "Firefox"
        case .safari: return "Safari"
        case .cookiesFile: return "cookies.txt"
        case .none: return "None"
        }
    }

    public var cliValue: String? {
        switch self {
        case .chrome: return "chrome"
        case .firefox: return "firefox"
        case .safari: return "safari"
        case .cookiesFile: return nil
        case .none: return nil
        }
    }

    public var helperText: String {
        switch self {
        case .chrome: return "Uses Chrome cookies (auto-falls back if unavailable)"
        case .firefox: return "Uses Firefox cookies (no Keychain prompt)"
        case .safari: return "Uses Safari cookies (needs Full Disk Access)"
        case .cookiesFile: return "Uses an exported Netscape cookies.txt file (works with Helium, Arc, Brave, Chrome)"
        case .none: return "Disabled — direct request without cookies"
        }
    }
}

public struct VideoMetadata: Equatable, Sendable {
    public let id: String
    public let title: String
    public let durationSeconds: Double?
    public let durationDisplay: String
    public let thumbnailURL: URL?
    public let uploader: String?
    public let platform: String
    public let resolutionLabel: String?
    public let maxHeight: Int?
    public let fps: Double?
    public let videoCodec: String?
    public let audioCodec: String?
    public let estimatedFilesizeText: String?
    public let uploadDateDisplay: String?
    public let chapterCount: Int
    public let subtitleLanguages: [String]
    public let availableResolutions: [String]
    public let webpageURL: String
    public let isLive: Bool

    public init(
        id: String,
        title: String,
        durationSeconds: Double?,
        durationDisplay: String,
        thumbnailURL: URL?,
        uploader: String?,
        platform: String,
        resolutionLabel: String?,
        maxHeight: Int? = nil,
        fps: Double? = nil,
        videoCodec: String? = nil,
        audioCodec: String? = nil,
        estimatedFilesizeText: String? = nil,
        uploadDateDisplay: String? = nil,
        chapterCount: Int = 0,
        subtitleLanguages: [String] = [],
        availableResolutions: [String] = [],
        webpageURL: String,
        isLive: Bool
    ) {
        self.id = id
        self.title = title
        self.durationSeconds = durationSeconds
        self.durationDisplay = durationDisplay
        self.thumbnailURL = thumbnailURL
        self.uploader = uploader
        self.platform = platform
        self.resolutionLabel = resolutionLabel
        self.maxHeight = maxHeight
        self.fps = fps
        self.videoCodec = videoCodec
        self.audioCodec = audioCodec
        self.estimatedFilesizeText = estimatedFilesizeText
        self.uploadDateDisplay = uploadDateDisplay
        self.chapterCount = chapterCount
        self.subtitleLanguages = subtitleLanguages
        self.availableResolutions = availableResolutions
        self.webpageURL = webpageURL
        self.isLive = isLive
    }
}

public struct DownloadProgress: Equatable, Sendable {
    public var fraction: Double
    public var percentText: String
    public var speedText: String
    public var etaText: String
    public var sizeText: String
    public var stageText: String
    public var isIndeterminate: Bool

    public init(
        fraction: Double = 0,
        percentText: String = "0%",
        speedText: String = "--",
        etaText: String = "--",
        sizeText: String = "",
        stageText: String = "Starting…",
        isIndeterminate: Bool = true
    ) {
        self.fraction = fraction
        self.percentText = percentText
        self.speedText = speedText
        self.etaText = etaText
        self.sizeText = sizeText
        self.stageText = stageText
        self.isIndeterminate = isIndeterminate
    }
}

public enum DownloadStage: Equatable, Sendable {
    case idle
    case downloading
    case completed(outputPath: String?)
    case cancelled
    case failed(message: String)

    public var isActive: Bool {
        if case .downloading = self { return true }
        return false
    }
}

public enum LogLevel: String, Sendable {
    case command
    case info
    case progress
    case warning
    case error
}

public struct LogEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let level: LogLevel
    public let message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), level: LogLevel, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.message = message
    }
}

public struct DownloadHistoryItem: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let title: String
    public let url: String
    public let outputPath: String?
    public let thumbnailPath: String?
    public let presetLabel: String
    public let platform: String
    public let routingLabel: String
    public let completedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        url: String,
        outputPath: String?,
        thumbnailPath: String? = nil,
        presetLabel: String,
        platform: String,
        routingLabel: String,
        completedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.outputPath = outputPath
        self.thumbnailPath = thumbnailPath
        self.presetLabel = presetLabel
        self.platform = platform
        self.routingLabel = routingLabel
        self.completedAt = completedAt
    }
}

public struct ToolPaths: Equatable, Sendable {
    public static let defaultYtDlp = "/opt/homebrew/bin/yt-dlp"
    public static let defaultFfmpeg = "/opt/homebrew/bin/ffmpeg"
    public static let defaultFfprobe = "/opt/homebrew/bin/ffprobe"
    public static let defaultDeno = "/opt/homebrew/bin/deno"

    public let ytDlpPath: String
    public let ffmpegPath: String
    public let ffprobePath: String
    public let denoPath: String
    public let bundledBinDirectory: String?

    public let ytDlpAvailable: Bool
    public let ffmpegAvailable: Bool
    public let ffprobeAvailable: Bool
    public let denoAvailable: Bool
    public let isStandaloneBundled: Bool

    public init(
        ytDlpPath: String? = nil,
        ffmpegPath: String? = nil,
        ffprobePath: String? = nil,
        denoPath: String? = nil
    ) {
        let fm = FileManager.default
        let searchDirs = Self.candidateBinDirectories()

        let resolvedYtDlp = ytDlpPath ?? Self.resolveBinary("yt-dlp", in: searchDirs, fallback: Self.defaultYtDlp)
        let resolvedFfmpeg = ffmpegPath ?? Self.resolveBinary("ffmpeg", in: searchDirs, fallback: Self.defaultFfmpeg)
        let resolvedFfprobe = ffprobePath ?? Self.resolveBinary("ffprobe", in: searchDirs, fallback: Self.defaultFfprobe)
        let resolvedDeno = denoPath ?? Self.resolveBinary("deno", in: searchDirs, fallback: Self.defaultDeno)

        self.ytDlpPath = resolvedYtDlp
        self.ffmpegPath = resolvedFfmpeg
        self.ffprobePath = resolvedFfprobe
        self.denoPath = resolvedDeno

        self.ytDlpAvailable = fm.isExecutableFile(atPath: resolvedYtDlp)
        self.ffmpegAvailable = fm.isExecutableFile(atPath: resolvedFfmpeg)
        self.ffprobeAvailable = fm.isExecutableFile(atPath: resolvedFfprobe)
        self.denoAvailable = fm.isExecutableFile(atPath: resolvedDeno)

        let bundleBin = Self.appBundledBinDirectory()
        let vendorBin = Self.devVendorBinDirectory()
        if let bundleBin, resolvedYtDlp.hasPrefix(bundleBin), resolvedFfmpeg.hasPrefix(bundleBin) {
            self.bundledBinDirectory = bundleBin
            self.isStandaloneBundled = true
        } else if let vendorBin, resolvedYtDlp.hasPrefix(vendorBin), resolvedFfmpeg.hasPrefix(vendorBin) {
            self.bundledBinDirectory = vendorBin
            self.isStandaloneBundled = true
        } else {
            self.bundledBinDirectory = nil
            self.isStandaloneBundled = false
        }
    }

    public var ffmpegDirectoryPath: String {
        URL(fileURLWithPath: ffmpegPath).deletingLastPathComponent().path
    }

    private static func appBundledBinDirectory() -> String? {
        guard let resourceURL = Bundle.main.resourceURL else { return nil }
        let binURL = resourceURL.appendingPathComponent("bin", isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: binURL.path, isDirectory: &isDir), isDir.boolValue {
            return binURL.path
        }
        return nil
    }

    private static func devVendorBinDirectory() -> String? {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let vendorBin = packageRoot.appendingPathComponent("Vendor/bin", isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: vendorBin.path, isDirectory: &isDir), isDir.boolValue {
            return vendorBin.path
        }
        return nil
    }

    private static func candidateBinDirectories() -> [String] {
        var dirs: [String] = []
        if let bundled = appBundledBinDirectory() { dirs.append(bundled) }
        if let vendor = devVendorBinDirectory() { dirs.append(vendor) }
        dirs.append(contentsOf: ["/opt/homebrew/bin", "/usr/local/bin"])
        return dirs
    }

    private static func resolveBinary(_ name: String, in directories: [String], fallback: String) -> String {
        let fm = FileManager.default
        for dir in directories {
            let candidate = URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent(name).path
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return fallback
    }
}
