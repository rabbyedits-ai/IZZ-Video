import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
public final class YTDLPService: ObservableObject {
    public static let creatorInstagramURL = URL(string: "https://www.instagram.com/izzedits.ai/")!

    @Published public var urlInput: String = ""
    @Published public var selectedPreset: FormatPreset {
        didSet {
            defaults.set(selectedPreset.rawValue, forKey: DefaultsKey.preset)
        }
    }
    @Published public var themeMode: AppThemeMode {
        didSet {
            defaults.set(themeMode.rawValue, forKey: DefaultsKey.themeMode)
        }
    }
    @Published public var appRunMode: AppRunMode {
        didSet {
            defaults.set(appRunMode.rawValue, forKey: DefaultsKey.appRunMode)
            onRunModeChanged?(appRunMode)
        }
    }
    @Published public var cookieBrowser: CookieBrowser {
        didSet {
            defaults.set(cookieBrowser.rawValue, forKey: DefaultsKey.cookieBrowser)
            if !isApplyingExtensionState {
                extensionCookiesPath = nil
                extensionCookiesSummary = nil
            }
            cookieFallbackNotice = nil
            lastFetchedKey = nil
        }
    }
    @Published public var cookiesFilePath: String {
        didSet {
            defaults.set(cookiesFilePath, forKey: DefaultsKey.cookiesFilePath)
            if !isApplyingExtensionState {
                extensionCookiesPath = nil
                extensionCookiesSummary = nil
            }
            lastFetchedKey = nil
        }
    }
    @Published public var folderRouting: FolderRoutingConfig {
        didSet {
            persistFolderRouting()
            defaults.set(folderRouting.defaultFolder, forKey: DefaultsKey.outputFolder)
        }
    }
    @Published public var customization: DownloadCustomization {
        didSet {
            persistCustomization()
        }
    }
    @Published public var keepRunningInMenuBar: Bool {
        didSet {
            defaults.set(keepRunningInMenuBar, forKey: DefaultsKey.keepRunningInMenuBar)
        }
    }
    @Published public var autoBringToFrontOnGrab: Bool {
        didSet {
            defaults.set(autoBringToFrontOnGrab, forKey: DefaultsKey.autoBringToFrontOnGrab)
        }
    }
    @Published public var autoMonitorClipboard: Bool {
        didSet {
            defaults.set(autoMonitorClipboard, forKey: DefaultsKey.autoMonitorClipboard)
            updateClipboardMonitorState()
        }
    }

    @Published public private(set) var metadata: VideoMetadata?
    @Published public private(set) var thumbnailImage: NSImage?
    @Published public private(set) var isFetchingInfo: Bool = false
    @Published public private(set) var fetchErrorMessage: String?
    @Published public private(set) var cookieFallbackNotice: String?
    @Published public private(set) var extensionCookiesPath: String?
    @Published public private(set) var extensionCookiesSummary: String?

    @Published public private(set) var isDownloadingThumbnail: Bool = false
    @Published public private(set) var lastSavedThumbnailPath: String?
    @Published public private(set) var thumbnailStatusMessage: String?

    @Published public private(set) var stage: DownloadStage = .idle
    @Published public private(set) var progress: DownloadProgress = DownloadProgress()
    @Published public private(set) var logs: [LogEntry] = []
    @Published public var isLogDrawerOpen: Bool = false
    @Published public private(set) var downloadHistory: [DownloadHistoryItem] = []

    @Published public private(set) var downloadQueue: [QueuedGrabRequest] = []
    @Published public private(set) var isBridgeListening: Bool = false
    @Published public private(set) var bridgePort: UInt16 = LocalBridgeServer.defaultPort
    @Published public private(set) var bridgeErrorMessage: String?
    @Published public private(set) var bridgeRequestsCount: Int = 0
    @Published public private(set) var ytDlpVersionText: String?
    @Published public private(set) var isUpdatingYtDlp: Bool = false

    public var onActivateWindowRequest: (() -> Void)?
    public var onRunModeChanged: ((AppRunMode) -> Void)?

    public let toolPaths: ToolPaths
    private let defaults: UserDefaults

    private enum DefaultsKey {
        static let preset = "IZZVideo.selectedPreset"
        static let themeMode = "IZZVideo.themeMode"
        static let appRunMode = "IZZVideo.appRunMode"
        static let cookieBrowser = "IZZVideo.cookieBrowser"
        static let cookiesFilePath = "IZZVideo.cookiesFilePath"
        static let outputFolder = "IZZVideo.outputFolder"
        static let folderRoutingJSON = "IZZVideo.folderRoutingJSON"
        static let customizationJSON = "IZZVideo.customizationJSON"
        static let keepRunningInMenuBar = "IZZVideo.keepRunningInMenuBar"
        static let autoBringToFrontOnGrab = "IZZVideo.autoBringToFrontOnGrab"
        static let autoMonitorClipboard = "IZZVideo.autoMonitorClipboard"

        // Legacy fallback keys
        static let legacyPreset = "EditsGrab.selectedPreset"
        static let legacyCookieBrowser = "EditsGrab.cookieBrowser"
        static let legacyCookiesFilePath = "EditsGrab.cookiesFilePath"
        static let legacyOutputFolder = "EditsGrab.outputFolder"
    }

    private var autoFetchTask: Task<Void, Never>?
    private var activeFetchTask: Task<Void, Never>?
    private var activeFetchHandle: ActiveProcessHandle?
    private var activeDownloadTask: Task<Void, Never>?
    private var activeDownloadHandle: ActiveProcessHandle?
    private var thumbnailTask: Task<Void, Never>?
    private var clipboardTask: Task<Void, Never>?
    private var lastObservedPasteboardCount: Int = NSPasteboard.general.changeCount
    private var bridgeServer: LocalBridgeServer?

    private var isApplyingExtensionState = false
    private var lastDeepLinkURL: String?
    private var lastDeepLinkAt: Date?
    private var lastFetchedKey: String?
    private var capturedOutputPath: String?
    private var activeDownloadLines: [String] = []
    private var streamIndex: Int = 0
    private var currentStreamLabel: String = "Downloading…"
    private var requestReferer: String?
    private var requestUserAgent: String?
    private var requestPageTitle: String?
    private var requestFallbackStreams: [String] = []

    public init(
        toolPaths: ToolPaths = ToolPaths(),
        defaults: UserDefaults = .standard,
        startBrowserBridge: Bool = false
    ) {
        self.toolPaths = toolPaths
        self.defaults = defaults

        if let rawPreset = defaults.string(forKey: DefaultsKey.preset) ?? defaults.string(forKey: DefaultsKey.legacyPreset),
           let savedPreset = FormatPreset(rawValue: rawPreset) {
            self.selectedPreset = savedPreset
        } else {
            self.selectedPreset = .bestMP4
        }

        if let rawTheme = defaults.string(forKey: DefaultsKey.themeMode),
           let savedTheme = AppThemeMode(rawValue: rawTheme) {
            self.themeMode = savedTheme
        } else {
            self.themeMode = .signalGlass
        }

        if let rawMode = defaults.string(forKey: DefaultsKey.appRunMode),
           let savedMode = AppRunMode(rawValue: rawMode) {
            self.appRunMode = savedMode
        } else {
            self.appRunMode = .windowAndMenuBar
        }

        if let rawCookie = defaults.string(forKey: DefaultsKey.cookieBrowser) ?? defaults.string(forKey: DefaultsKey.legacyCookieBrowser),
           let savedCookie = CookieBrowser(rawValue: rawCookie) {
            self.cookieBrowser = savedCookie
        } else {
            self.cookieBrowser = .chrome
        }

        self.cookiesFilePath = defaults.string(forKey: DefaultsKey.cookiesFilePath)
            ?? defaults.string(forKey: DefaultsKey.legacyCookiesFilePath)
            ?? ""

        let fallbackDownloads = Self.defaultDownloadsPath()
        let baseOutput = (defaults.string(forKey: DefaultsKey.outputFolder)
            ?? defaults.string(forKey: DefaultsKey.legacyOutputFolder))
            .flatMap { $0.isEmpty ? nil : $0 } ?? fallbackDownloads

        if let routingData = defaults.data(forKey: DefaultsKey.folderRoutingJSON),
           let decodedRouting = try? JSONDecoder().decode(FolderRoutingConfig.self, from: routingData) {
            self.folderRouting = decodedRouting
        } else {
            self.folderRouting = FolderRoutingConfig(defaultFolder: baseOutput)
        }

        if let custData = defaults.data(forKey: DefaultsKey.customizationJSON),
           let decodedCust = try? JSONDecoder().decode(DownloadCustomization.self, from: custData) {
            self.customization = decodedCust
        } else {
            self.customization = DownloadCustomization()
        }

        if defaults.object(forKey: DefaultsKey.keepRunningInMenuBar) != nil {
            self.keepRunningInMenuBar = defaults.bool(forKey: DefaultsKey.keepRunningInMenuBar)
        } else {
            self.keepRunningInMenuBar = true
        }

        // Silent extension download in Menu Bar by default (never steals window focus unless enabled)
        if defaults.object(forKey: DefaultsKey.autoBringToFrontOnGrab) != nil {
            self.autoBringToFrontOnGrab = defaults.bool(forKey: DefaultsKey.autoBringToFrontOnGrab)
        } else {
            self.autoBringToFrontOnGrab = false
        }

        if defaults.object(forKey: DefaultsKey.autoMonitorClipboard) != nil {
            self.autoMonitorClipboard = defaults.bool(forKey: DefaultsKey.autoMonitorClipboard)
        } else {
            self.autoMonitorClipboard = false
        }

        loadDownloadHistory()

        if startBrowserBridge {
            self.startBrowserBridge()
            self.refreshYtDlpVersion()
        }
        updateClipboardMonitorState()
    }

    public static func defaultDownloadsPath() -> String {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path
            ?? (NSHomeDirectory() + "/Downloads")
    }

    // Backwards-compatible accessor for existing tests and views
    public var outputFolderPath: String {
        get { folderRouting.defaultFolder }
        set { folderRouting.defaultFolder = newValue }
    }

    public var resolvedDestination: (category: FolderRoutingCategory, path: String, isCustomRoute: Bool) {
        folderRouting.resolvedDestination(for: selectedPreset, metadata: metadata)
    }

    public var activeOutputFolderPath: String {
        resolvedDestination.path
    }

    public var isOutputFolderAvailable: Bool {
        var isDir: ObjCBool = false
        let path = activeOutputFolderPath
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    public var isExternalVolumeOutput: Bool {
        activeOutputFolderPath.hasPrefix("/Volumes/")
    }

    public var displayOutputFolder: String {
        Self.abbreviatedDisplayPath(activeOutputFolderPath)
    }

    public static func abbreviatedDisplayPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == home { return "~" }
        if path.hasPrefix(home + "/") {
            return "~" + String(path.dropFirst(home.count))
        }
        return path
    }

    public var hasValidCookiesFile: Bool {
        !cookiesFilePath.isEmpty && FileManager.default.isReadableFile(atPath: cookiesFilePath)
    }

    public var displayCookiesFileName: String {
        guard !cookiesFilePath.isEmpty else { return "No cookies.txt selected" }
        return URL(fileURLWithPath: cookiesFilePath).lastPathComponent
    }

    public var canFetchInfo: Bool {
        toolPaths.ytDlpAvailable && !stage.isActive && YTDLPParser.isValidSupportedURL(urlInput)
    }

    public var canStartDownload: Bool {
        toolPaths.ytDlpAvailable && !stage.isActive && YTDLPParser.isValidSupportedURL(urlInput)
    }

    public var canDownloadThumbnail: Bool {
        metadata?.thumbnailURL != nil && !isDownloadingThumbnail
    }

    public func openCreatorInstagram() {
        NSWorkspace.shared.open(Self.creatorInstagramURL)
    }

    public func chooseCookiesFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.plainText, .item]
        panel.prompt = "Select cookies.txt"
        panel.message = "Choose a Netscape-format cookies.txt exported from your browser (works for Instagram, X, YouTube)."

        if panel.runModal() == .OK, let selectedURL = panel.url {
            cookiesFilePath = selectedURL.path
            cookieBrowser = .cookiesFile
            if YTDLPParser.isValidSupportedURL(urlInput) && !stage.isActive {
                fetchInfo(force: true)
            }
        }
    }

    public func handleURLTextChanged(_ newValue: String) {
        autoFetchTask?.cancel()
        fetchErrorMessage = nil
        lastSavedThumbnailPath = nil
        thumbnailStatusMessage = nil
        if case .failed = stage {
            stage = .idle
        }

        if !isApplyingExtensionState {
            requestReferer = nil
            requestUserAgent = nil
            requestPageTitle = nil
            requestFallbackStreams = []
        }

        let normalized = YTDLPParser.normalizedURLString(newValue)
        if normalized.isEmpty {
            metadata = nil
            thumbnailImage = nil
            lastFetchedKey = nil
            cookieFallbackNotice = nil
            return
        }

        guard YTDLPParser.isValidSupportedURL(normalized), !stage.isActive else {
            return
        }

        let fetchKey = "\(normalized)|\(cookieBrowser.rawValue)|\(cookiesFilePath)"
        guard fetchKey != lastFetchedKey else { return }

        // Snappy auto-preview right as link is pasted or typed
        autoFetchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self else { return }
            self.fetchInfo(force: false)
        }
    }

    public func pasteFromClipboardAndFetch() {
        guard let clip = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !clip.isEmpty else {
            return
        }
        requestReferer = nil
        requestUserAgent = nil
        requestPageTitle = nil
        requestFallbackStreams = []
        urlInput = clip
        if YTDLPParser.isValidSupportedURL(clip) {
            autoFetchTask?.cancel()
            fetchInfo(force: true)
        }
    }

    public func clearExtensionCookies() {
        extensionCookiesPath = nil
        extensionCookiesSummary = nil
        lastFetchedKey = nil
    }

    public func clearURL() {
        autoFetchTask?.cancel()
        activeFetchHandle?.cancel()
        activeFetchTask?.cancel()
        thumbnailTask?.cancel()
        urlInput = ""
        metadata = nil
        thumbnailImage = nil
        fetchErrorMessage = nil
        cookieFallbackNotice = nil
        extensionCookiesPath = nil
        extensionCookiesSummary = nil
        lastSavedThumbnailPath = nil
        thumbnailStatusMessage = nil
        requestReferer = nil
        requestUserAgent = nil
        requestPageTitle = nil
        requestFallbackStreams = []
        isFetchingInfo = false
        lastFetchedKey = nil
        if case .failed = stage {
            stage = .idle
        }
    }

    private func effectiveCookieSettings() -> (browser: CookieBrowser, filePath: String?, displayName: String) {
        if let extensionCookiesPath,
           !extensionCookiesPath.isEmpty,
           FileManager.default.isReadableFile(atPath: extensionCookiesPath) {
            return (.cookiesFile, extensionCookiesPath, extensionCookiesSummary ?? "Browser Extension")
        }
        return (cookieBrowser, cookiesFilePath, cookieBrowser.displayName)
    }

    public func fetchInfo(force: Bool = true) {
        let normalized = YTDLPParser.normalizedURLString(urlInput)
        guard YTDLPParser.isValidSupportedURL(normalized) else {
            fetchErrorMessage = "Enter a valid HTTP/HTTPS website or video URL."
            return
        }
        guard toolPaths.ytDlpAvailable else {
            fetchErrorMessage = "yt-dlp binary not found."
            return
        }
        let cookieSettings = effectiveCookieSettings()
        if cookieSettings.browser == .cookiesFile &&
            (cookieSettings.filePath?.isEmpty != false ||
             !FileManager.default.isReadableFile(atPath: cookieSettings.filePath ?? "")) {
            fetchErrorMessage = "No readable cookies.txt file selected. Click 'Choose cookies.txt…' or install Browser Extension."
            return
        }

        let fetchKey = "\(normalized)|\(cookieSettings.browser.rawValue)|\(cookieSettings.filePath ?? "")|\(requestReferer ?? "")"
        if !force && fetchKey == lastFetchedKey && metadata != nil {
            return
        }

        autoFetchTask?.cancel()
        activeFetchHandle?.cancel()
        activeFetchTask?.cancel()
        thumbnailTask?.cancel()

        fetchErrorMessage = nil
        cookieFallbackNotice = nil
        if case .failed = stage {
            stage = .idle
        }
        isFetchingInfo = true
        lastFetchedKey = fetchKey

        let requestedBrowser = cookieSettings.browser
        let requestedBrowserLabel = cookieSettings.displayName
        let requestedCookiesFile = cookieSettings.filePath
        let referer = requestReferer
        let userAgent = requestUserAgent
        let fallbackStreams = requestFallbackStreams
        let ytDlpPath = toolPaths.ytDlpPath
        let ffmpegLocation = toolPaths.ffmpegDirectoryPath
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)

        activeFetchTask = Task { [weak self] in
            guard let self else { return }
            do {
                var outcome = try await self.runFetchPassWithCookieFallback(
                    targetURL: normalized,
                    requestedBrowser: requestedBrowser,
                    requestedBrowserLabel: requestedBrowserLabel,
                    cookiesFilePath: requestedCookiesFile,
                    referer: referer,
                    userAgent: userAgent,
                    ytDlpPath: ytDlpPath,
                    ffmpegLocation: ffmpegLocation,
                    environment: env
                )
                guard !outcome.cancelled else {
                    self.isFetchingInfo = false
                    return
                }

                if outcome.exitCode != 0 && YTDLPParser.isExtractorFallbackEligibleError(outcome.stderrLines) {
                    for streamURL in fallbackStreams.prefix(2) where streamURL != normalized {
                        self.appendLog(level: .info, message: "Trying sniffed stream for preview: \(streamURL)")
                        let fallbackOutcome = try await self.runFetchPassWithCookieFallback(
                            targetURL: streamURL,
                            requestedBrowser: requestedBrowser,
                            requestedBrowserLabel: requestedBrowserLabel,
                            cookiesFilePath: requestedCookiesFile,
                            referer: referer ?? normalized,
                            userAgent: userAgent,
                            ytDlpPath: ytDlpPath,
                            ffmpegLocation: ffmpegLocation,
                            environment: env
                        )
                        guard !fallbackOutcome.cancelled else {
                            self.isFetchingInfo = false
                            return
                        }
                        outcome = fallbackOutcome
                        if outcome.exitCode == 0 {
                            self.isApplyingExtensionState = true
                            self.urlInput = streamURL
                            self.requestReferer = referer ?? normalized
                            self.isApplyingExtensionState = false
                            break
                        }
                    }
                }

                if outcome.exitCode == 0 {
                    let parsed = try YTDLPParser.parseMetadata(from: outcome.stdoutData)
                    self.metadata = parsed
                    self.fetchErrorMessage = nil
                    self.isFetchingInfo = false
                    self.appendLog(level: .info, message: "Preview ready: \(parsed.title) (\(parsed.resolutionLabel ?? parsed.durationDisplay))")
                    self.loadThumbnail(from: parsed.thumbnailURL)
                } else {
                    self.metadata = nil
                    self.thumbnailImage = nil
                    self.isFetchingInfo = false
                    self.lastFetchedKey = nil
                    self.fetchErrorMessage = YTDLPParser.friendlyErrorMessage(
                        from: outcome.stderrLines,
                        exitCode: outcome.exitCode,
                        requestedBrowserName: requestedBrowserLabel,
                        usedDirectFallback: outcome.usedDirectFallback
                    )
                }
            } catch is CancellationError {
                self.isFetchingInfo = false
            } catch {
                self.isFetchingInfo = false
                self.lastFetchedKey = nil
                self.fetchErrorMessage = error.localizedDescription
                self.appendLog(level: .error, message: error.localizedDescription)
            }
        }
    }

    private func runFetchPassWithCookieFallback(
        targetURL: String,
        requestedBrowser: CookieBrowser,
        requestedBrowserLabel: String,
        cookiesFilePath: String?,
        referer: String?,
        userAgent: String?,
        ytDlpPath: String,
        ffmpegLocation: String,
        environment: [String: String]
    ) async throws -> (exitCode: Int32, stdoutData: Data, stderrLines: [String], usedDirectFallback: Bool, cancelled: Bool) {
        var usedDirectFallback = false

        var args = YTDLPParser.buildInfoArguments(
            url: targetURL,
            cookies: requestedBrowser,
            cookiesFilePath: cookiesFilePath,
            ffmpegLocation: ffmpegLocation,
            referer: referer,
            userAgent: userAgent
        )
        appendLog(level: .command, message: "$ " + YTDLPParser.shellCommandPreview(executable: ytDlpPath, arguments: args))

        var handle = ActiveProcessHandle()
        activeFetchHandle = handle
        var result = try await ProcessRunner.runBuffered(
            executable: ytDlpPath,
            arguments: args,
            environment: environment,
            handle: handle
        )
        if Task.isCancelled || handle.isCancelled {
            return (result.exitCode, result.stdoutData, [], usedDirectFallback, true)
        }

        var stderrLines = Self.parseStderrLines(from: result.stderrData)
        logStderrLines(stderrLines)

        let canRetryWithoutCookies = requestedBrowser != .none && requestedBrowser != .cookiesFile
        if result.exitCode != 0 && canRetryWithoutCookies && YTDLPParser.isLocalCookieAccessError(stderrLines) {
            appendLog(
                level: .warning,
                message: "\(requestedBrowserLabel) cookies unavailable locally — retrying directly without cookies…"
            )
            usedDirectFallback = true
            cookieFallbackNotice = "\(requestedBrowserLabel) cookies blocked/missing — ran without cookies"

            args = YTDLPParser.buildInfoArguments(
                url: targetURL,
                cookies: .none,
                ffmpegLocation: ffmpegLocation,
                referer: referer,
                userAgent: userAgent
            )
            appendLog(level: .command, message: "$ " + YTDLPParser.shellCommandPreview(executable: ytDlpPath, arguments: args))

            handle = ActiveProcessHandle()
            activeFetchHandle = handle
            result = try await ProcessRunner.runBuffered(
                executable: ytDlpPath,
                arguments: args,
                environment: environment,
                handle: handle
            )
            if Task.isCancelled || handle.isCancelled {
                return (result.exitCode, result.stdoutData, [], usedDirectFallback, true)
            }

            stderrLines = Self.parseStderrLines(from: result.stderrData)
            logStderrLines(stderrLines)
        }

        return (result.exitCode, result.stdoutData, stderrLines, usedDirectFallback, false)
    }

    public func downloadCurrentThumbnail(revealAfterSave: Bool = true) {
        guard let meta = metadata, let thumbURL = meta.thumbnailURL, !isDownloadingThumbnail else { return }

        let targetDir = folderRouting.resolvedThumbnailDirectory(fallbackVideoPath: activeOutputFolderPath)
        isDownloadingThumbnail = true
        thumbnailStatusMessage = nil

        let ffmpegPath = toolPaths.ffmpegPath
        let ffmpegAvailable = toolPaths.ffmpegAvailable
        let safeTitle = YTDLPParser.sanitizedOutputFilename(meta.title) ?? "IZZ-Video-\(meta.id)"
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)

        Task { [weak self] in
            guard let self else { return }
            defer { self.isDownloadingThumbnail = false }

            do {
                try FileManager.default.createDirectory(atPath: targetDir, withIntermediateDirectories: true)

                var req = URLRequest(url: thumbURL, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
                req.setValue(
                    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Safari/605.1.15",
                    forHTTPHeaderField: "User-Agent"
                )
                let (data, _) = try await URLSession.shared.data(for: req)

                let finalURL = URL(fileURLWithPath: targetDir, isDirectory: true)
                    .appendingPathComponent("\(safeTitle) - Thumbnail.jpg")

                // Write raw thumbnail to temp and convert to universal clean JPG via bundled ffmpeg (or AppKit fallback)
                let tempURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("izz-thumb-\(UUID().uuidString).img")
                try data.write(to: tempURL)
                defer { try? FileManager.default.removeItem(at: tempURL) }

                var wroteJPG = false
                if ffmpegAvailable {
                    let conv = try await ProcessRunner.runBuffered(
                        executable: ffmpegPath,
                        arguments: ["-y", "-i", tempURL.path, "-q:v", "2", finalURL.path],
                        environment: env,
                        handle: ActiveProcessHandle()
                    )
                    if conv.exitCode == 0 && FileManager.default.fileExists(atPath: finalURL.path) {
                        wroteJPG = true
                    }
                }

                if !wroteJPG {
                    if let img = NSImage(data: data),
                       let tiff = img.tiffRepresentation,
                       let rep = NSBitmapImageRep(data: tiff),
                       let jpgData = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.94]) {
                        try jpgData.write(to: finalURL)
                        wroteJPG = true
                    } else {
                        let fallbackExt = thumbURL.pathExtension.isEmpty ? "jpg" : thumbURL.pathExtension
                        let rawOut = URL(fileURLWithPath: targetDir, isDirectory: true)
                            .appendingPathComponent("\(safeTitle) - Thumbnail.\(fallbackExt)")
                        try data.write(to: rawOut)
                        self.lastSavedThumbnailPath = rawOut.path
                        self.thumbnailStatusMessage = "Saved thumbnail"
                        self.appendLog(level: .info, message: "Saved thumbnail: \(rawOut.path)")
                        if revealAfterSave {
                            NSWorkspace.shared.activateFileViewerSelecting([rawOut])
                        }
                        return
                    }
                }

                self.lastSavedThumbnailPath = finalURL.path
                self.thumbnailStatusMessage = "Thumbnail saved"
                self.appendLog(level: .info, message: "Saved thumbnail: \(finalURL.path)")
                if revealAfterSave {
                    NSWorkspace.shared.activateFileViewerSelecting([finalURL])
                }
            } catch {
                self.thumbnailStatusMessage = "Thumbnail save failed"
                self.appendLog(level: .error, message: "Thumbnail download failed: \(error.localizedDescription)")
            }
        }
    }

    public func startDownload() {
        let normalized = YTDLPParser.normalizedURLString(urlInput)
        guard YTDLPParser.isValidSupportedURL(normalized) else {
            stage = .failed(message: "Enter a valid video URL first.")
            return
        }
        guard toolPaths.ytDlpAvailable else {
            stage = .failed(message: "yt-dlp binary not found.")
            return
        }
        let cookieSettings = effectiveCookieSettings()
        if cookieSettings.browser == .cookiesFile &&
            (cookieSettings.filePath?.isEmpty != false ||
             !FileManager.default.isReadableFile(atPath: cookieSettings.filePath ?? "")) {
            stage = .failed(message: "No readable cookies.txt file selected.")
            return
        }
        guard !stage.isActive else { return }

        let route = resolvedDestination
        let outputDir = route.path
        if !FileManager.default.fileExists(atPath: outputDir) {
            if outputDir.hasPrefix("/Volumes/") && !FileManager.default.fileExists(atPath: "/Volumes/") {
                stage = .failed(message: "Output folder unavailable (\(outputDir)).")
                return
            }
            do {
                try FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
            } catch {
                stage = .failed(message: "Cannot access \(route.category.shortTag) (\(outputDir)): \(error.localizedDescription)")
                return
            }
        }

        autoFetchTask?.cancel()
        fetchErrorMessage = nil
        capturedOutputPath = nil
        activeDownloadLines.removeAll()
        streamIndex = 0
        currentStreamLabel = selectedPreset.isAudioOnly
            ? "Downloading audio → \(route.category.shortTag)…"
            : "Downloading → \(route.category.shortTag)…"

        stage = .downloading
        progress = DownloadProgress(
            fraction: 0,
            percentText: "0%",
            speedText: "--",
            etaText: "--",
            sizeText: "",
            stageText: "Preparing (\(route.category.shortTag))…",
            isIndeterminate: true
        )

        let requestedBrowser = cookieSettings.browser
        let requestedBrowserLabel = cookieSettings.displayName
        let requestedCookiesFile = cookieSettings.filePath
        let preset = selectedPreset
        let activeCustomization = customization
        let referer = requestReferer
        let userAgent = requestUserAgent
        let pageTitle = requestPageTitle
        let fallbackStreams = requestFallbackStreams
        let ytDlpPath = toolPaths.ytDlpPath
        let ffmpegLocation = toolPaths.ffmpegDirectoryPath
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)
        let titleSnapshot = metadata?.title ?? requestPageTitle ?? normalized
        let platformSnapshot = metadata?.platform ?? "Web"
        let routeLabel = route.category.shortTag

        activeDownloadTask = Task { [weak self] in
            guard let self else { return }

            do {
                var result = try await self.runDownloadWithCookieFallback(
                    targetURL: normalized,
                    preset: preset,
                    requestedBrowser: requestedBrowser,
                    requestedBrowserLabel: requestedBrowserLabel,
                    cookiesFilePath: requestedCookiesFile,
                    outputDir: outputDir,
                    referer: referer,
                    userAgent: userAgent,
                    pageTitleOverride: pageTitle,
                    customization: activeCustomization,
                    ytDlpPath: ytDlpPath,
                    ffmpegLocation: ffmpegLocation,
                    environment: env
                )
                if result.cancelled { return }

                if result.exitCode != 0 && YTDLPParser.isExtractorFallbackEligibleError(self.activeDownloadLines) {
                    for streamURL in fallbackStreams.prefix(2) where streamURL != normalized {
                        self.appendLog(level: .info, message: "Switching to sniffed stream: \(streamURL)")
                        self.capturedOutputPath = nil
                        self.activeDownloadLines.removeAll()
                        self.streamIndex = 0
                        self.progress = DownloadProgress(
                            fraction: 0,
                            percentText: "0%",
                            speedText: "--",
                            etaText: "--",
                            sizeText: "",
                            stageText: "Downloading sniffed stream…",
                            isIndeterminate: true
                        )

                        result = try await self.runDownloadWithCookieFallback(
                            targetURL: streamURL,
                            preset: preset,
                            requestedBrowser: requestedBrowser,
                            requestedBrowserLabel: requestedBrowserLabel,
                            cookiesFilePath: requestedCookiesFile,
                            outputDir: outputDir,
                            referer: referer ?? normalized,
                            userAgent: userAgent,
                            pageTitleOverride: pageTitle,
                            customization: activeCustomization,
                            ytDlpPath: ytDlpPath,
                            ffmpegLocation: ffmpegLocation,
                            environment: env
                        )
                        if result.cancelled { return }
                        if result.exitCode == 0 { break }
                    }
                }

                if result.exitCode == 0 {
                    let finalPath = self.resolveFinalOutputPath()
                    if activeCustomization.alsoSaveThumbnail {
                        self.relocateCompanionThumbnailIfNeeded(near: finalPath, fallbackOutputDir: outputDir)
                    }
                    self.progress.fraction = 1.0
                    self.progress.percentText = "100%"
                    self.progress.etaText = "00:00"
                    self.progress.isIndeterminate = false
                    self.progress.stageText = "Saved to \(routeLabel)"
                    self.stage = .completed(outputPath: finalPath)
                    self.recordHistoryItem(
                        title: titleSnapshot,
                        url: normalized,
                        outputPath: finalPath,
                        presetLabel: preset.shortLabel,
                        platform: platformSnapshot,
                        routingLabel: routeLabel
                    )
                    if let finalPath {
                        self.appendLog(level: .info, message: "Saved to \(routeLabel): \(finalPath)")
                    }
                } else {
                    let message = YTDLPParser.friendlyErrorMessage(
                        from: self.activeDownloadLines,
                        exitCode: result.exitCode,
                        requestedBrowserName: requestedBrowserLabel,
                        usedDirectFallback: result.usedDirectFallback
                    )
                    self.progress.isIndeterminate = false
                    self.progress.stageText = "Failed"
                    self.stage = .failed(message: message)
                }

                self.processNextQueuedGrabIfNeeded()
            } catch is CancellationError {
                self.stage = .cancelled
                self.progress.isIndeterminate = false
                self.progress.stageText = "Cancelled"
            } catch {
                self.progress.isIndeterminate = false
                self.stage = .failed(message: error.localizedDescription)
                self.appendLog(level: .error, message: error.localizedDescription)
                self.processNextQueuedGrabIfNeeded()
            }
        }
    }

    private func relocateCompanionThumbnailIfNeeded(near videoPath: String?, fallbackOutputDir: String) {
        let thumbTargetDir = folderRouting.resolvedThumbnailDirectory(fallbackVideoPath: fallbackOutputDir)
        guard let videoPath else { return }
        let thumbFolder = URL(fileURLWithPath: thumbTargetDir, isDirectory: true)
        let videoURL = URL(fileURLWithPath: videoPath)
        let baseName = videoURL.deletingPathExtension().lastPathComponent
        let currentThumb = videoURL.deletingLastPathComponent().appendingPathComponent(baseName + ".jpg")
        guard FileManager.default.fileExists(atPath: currentThumb.path),
              currentThumb.deletingLastPathComponent().standardizedFileURL != thumbFolder.standardizedFileURL else {
            return
        }
        try? FileManager.default.createDirectory(at: thumbFolder, withIntermediateDirectories: true)
        let dest = thumbFolder.appendingPathComponent(baseName + ".jpg")
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.moveItem(at: currentThumb, to: dest)
    }

    private func runDownloadWithCookieFallback(
        targetURL: String,
        preset: FormatPreset,
        requestedBrowser: CookieBrowser,
        requestedBrowserLabel: String,
        cookiesFilePath: String?,
        outputDir: String,
        referer: String?,
        userAgent: String?,
        pageTitleOverride: String?,
        customization: DownloadCustomization,
        ytDlpPath: String,
        ffmpegLocation: String,
        environment: [String: String]
    ) async throws -> (exitCode: Int32, usedDirectFallback: Bool, cancelled: Bool) {
        var usedDirectFallback = false

        var exitCode = try await executeDownloadPass(
            url: targetURL,
            preset: preset,
            cookies: requestedBrowser,
            cookiesFilePath: cookiesFilePath,
            outputDirectory: outputDir,
            ffmpegLocation: ffmpegLocation,
            referer: referer,
            userAgent: userAgent,
            pageTitleOverride: pageTitleOverride,
            customization: customization,
            ytDlpPath: ytDlpPath,
            environment: environment
        )

        if let handle = activeDownloadHandle, handle.isCancelled || Task.isCancelled {
            stage = .cancelled
            progress.isIndeterminate = false
            progress.stageText = "Cancelled"
            appendLog(level: .warning, message: "Download cancelled by user.")
            return (exitCode, usedDirectFallback, true)
        }

        let canRetryWithoutCookies = requestedBrowser != .none && requestedBrowser != .cookiesFile
        if exitCode != 0 && canRetryWithoutCookies && YTDLPParser.isLocalCookieAccessError(activeDownloadLines) {
            appendLog(
                level: .warning,
                message: "\(requestedBrowserLabel) cookies unavailable locally — retrying download directly without cookies…"
            )
            usedDirectFallback = true
            cookieFallbackNotice = "\(requestedBrowserLabel) cookies blocked/missing — ran without cookies"
            capturedOutputPath = nil
            activeDownloadLines.removeAll()
            streamIndex = 0
            progress = DownloadProgress(
                fraction: 0,
                percentText: "0%",
                speedText: "--",
                etaText: "--",
                sizeText: "",
                stageText: "Retrying without cookies…",
                isIndeterminate: true
            )

            exitCode = try await executeDownloadPass(
                url: targetURL,
                preset: preset,
                cookies: .none,
                cookiesFilePath: nil,
                outputDirectory: outputDir,
                ffmpegLocation: ffmpegLocation,
                referer: referer,
                userAgent: userAgent,
                pageTitleOverride: pageTitleOverride,
                customization: customization,
                ytDlpPath: ytDlpPath,
                environment: environment
            )

            if let handle = activeDownloadHandle, handle.isCancelled || Task.isCancelled {
                stage = .cancelled
                progress.isIndeterminate = false
                progress.stageText = "Cancelled"
                appendLog(level: .warning, message: "Download cancelled by user.")
                return (exitCode, usedDirectFallback, true)
            }
        }

        return (exitCode, usedDirectFallback, false)
    }

    private func executeDownloadPass(
        url: String,
        preset: FormatPreset,
        cookies: CookieBrowser,
        cookiesFilePath: String?,
        outputDirectory: String,
        ffmpegLocation: String,
        referer: String?,
        userAgent: String?,
        pageTitleOverride: String?,
        customization: DownloadCustomization,
        ytDlpPath: String,
        environment: [String: String]
    ) async throws -> Int32 {
        let args = YTDLPParser.buildDownloadArguments(
            url: url,
            preset: preset,
            cookies: cookies,
            cookiesFilePath: cookiesFilePath,
            outputDirectory: outputDirectory,
            ffmpegLocation: ffmpegLocation,
            referer: referer,
            userAgent: userAgent,
            pageTitleOverride: pageTitleOverride,
            customization: customization
        )
        appendLog(level: .command, message: "$ " + YTDLPParser.shellCommandPreview(executable: ytDlpPath, arguments: args))

        let handle = ActiveProcessHandle()
        activeDownloadHandle = handle

        let exitCode = try await ProcessRunner.runStreaming(
            executable: ytDlpPath,
            arguments: args,
            environment: environment,
            handle: handle
        ) { [weak self] line in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeDownloadLines.append(line)
                self.handleDownloadOutputLine(line, preset: preset)
            }
        }

        try? await Task.sleep(for: .milliseconds(60))
        return exitCode
    }

    public func cancelDownload() {
        activeDownloadHandle?.cancel()
        activeDownloadTask?.cancel()
    }

    public func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Default Folder"
        panel.message = "Choose your fallback download folder."

        if FileManager.default.fileExists(atPath: folderRouting.defaultFolder) {
            panel.directoryURL = URL(fileURLWithPath: folderRouting.defaultFolder)
        }

        if panel.runModal() == .OK, let selectedURL = panel.url {
            folderRouting.defaultFolder = selectedURL.path
        }
    }

    public func chooseFolder(for category: FolderRoutingCategory) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select \(category.shortTag)"
        panel.message = "Choose dedicated save folder for \(category.label)."

        let current = folderRouting.customPath(for: category)
        let startPath = !current.isEmpty ? current : folderRouting.defaultFolder
        if FileManager.default.fileExists(atPath: startPath) {
            panel.directoryURL = URL(fileURLWithPath: startPath)
        }

        if panel.runModal() == .OK, let selectedURL = panel.url {
            folderRouting.setCustomPath(selectedURL.path, for: category)
        }
    }

    public func resetFolder(for category: FolderRoutingCategory) {
        folderRouting.setCustomPath("", for: category)
    }

    public func openFolder(for category: FolderRoutingCategory) {
        let custom = folderRouting.customPath(for: category)
        let target = custom.isEmpty ? folderRouting.defaultFolder : custom
        try? FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: target))
    }

    public func setupOrganizedIZZFolders() {
        let baseURL = URL(fileURLWithPath: Self.defaultDownloadsPath(), isDirectory: true)
            .appendingPathComponent("IZZ Video", isDirectory: true)
        folderRouting.smartRoutingEnabled = true
        folderRouting.defaultFolder = baseURL.path
        for cat in FolderRoutingCategory.allCases {
            let sub = baseURL.appendingPathComponent(cat.subfolderName, isDirectory: true)
            try? FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            folderRouting.setCustomPath(sub.path, for: cat)
        }
        appendLog(level: .info, message: "Configured smart folders under \(baseURL.path)")
    }

    public func openOutputFolder() {
        if case .completed(let path) = stage,
           let path,
           FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return
        }
        let target = activeOutputFolderPath
        try? FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
        NSWorkspace.shared.open(URL(fileURLWithPath: target))
    }

    public func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    public func startBrowserBridge(port: UInt16 = LocalBridgeServer.defaultPort) {
        bridgeServer?.stop()
        bridgeErrorMessage = nil

        let server = LocalBridgeServer(
            port: port,
            healthProvider: { [weak self] in
                await MainActor.run {
                    guard let self else {
                        return BridgeHealthResponse(
                            ok: false,
                            port: Int(port),
                            stage: "unavailable",
                            percent: 0,
                            activeURL: nil,
                            queueCount: 0,
                            ytDlpAvailable: false,
                            ffmpegAvailable: false
                        )
                    }
                    return self.currentBridgeHealth()
                }
            },
            grabHandler: { [weak self] request in
                await MainActor.run {
                    guard let self else {
                        return BridgeGrabResponse(
                            ok: false,
                            accepted: false,
                            queued: false,
                            queuePosition: 0,
                            url: request.url,
                            preset: (request.preset ?? .bestMP4).rawValue,
                            cookiesSynced: 0,
                            message: "IZZ Video service unavailable."
                        )
                    }
                    return self.handleIncomingBrowserGrab(request)
                }
            }
        )
        bridgeServer = server

        Task { [weak self] in
            do {
                let bound = try await server.start()
                guard let self else { return }
                self.bridgePort = bound
                self.isBridgeListening = true
                self.bridgeErrorMessage = nil
                self.appendLog(level: .info, message: "Browser bridge listening on 127.0.0.1:\(bound)")
            } catch {
                guard let self else { return }
                self.isBridgeListening = false
                self.bridgeErrorMessage = error.localizedDescription
                self.appendLog(level: .warning, message: "Browser bridge unavailable: \(error.localizedDescription)")
            }
        }
    }

    public func stopBrowserBridge() {
        bridgeServer?.stop()
        bridgeServer = nil
        isBridgeListening = false
    }

    public func currentBridgeHealth() -> BridgeHealthResponse {
        let stageString: String
        switch stage {
        case .idle: stageString = "idle"
        case .downloading: stageString = "downloading"
        case .completed: stageString = "completed"
        case .cancelled: stageString = "cancelled"
        case .failed: stageString = "failed"
        }
        return BridgeHealthResponse(
            ok: true,
            app: "IZZ Video",
            version: "2.0.0",
            port: Int(bridgePort),
            stage: stageString,
            percent: progress.fraction * 100.0,
            activeURL: urlInput.isEmpty ? nil : urlInput,
            activeTitle: metadata?.title ?? requestPageTitle,
            speedText: stage.isActive ? progress.speedText : nil,
            etaText: stage.isActive ? progress.etaText : nil,
            queueCount: downloadQueue.count,
            ytDlpAvailable: toolPaths.ytDlpAvailable,
            ffmpegAvailable: toolPaths.ffmpegAvailable
        )
    }

    @discardableResult
    public func handleDeepLink(_ deepLinkURL: URL) -> Bool {
        guard let request = IZZDeepLink.parse(deepLinkURL) else {
            return false
        }
        let now = Date()
        if lastDeepLinkURL == deepLinkURL.absoluteString,
           let lastAt = lastDeepLinkAt,
           now.timeIntervalSince(lastAt) < 0.6 {
            return true
        }
        lastDeepLinkURL = deepLinkURL.absoluteString
        lastDeepLinkAt = now
        _ = handleIncomingBrowserGrab(request)
        return true
    }

    @discardableResult
    public func handleIncomingBrowserGrab(_ request: BrowserGrabRequest) -> BridgeGrabResponse {
        let normalized = YTDLPParser.normalizedURLString(request.url)
        let targetPreset = request.preset ?? selectedPreset

        guard YTDLPParser.isValidSupportedURL(normalized) else {
            return BridgeGrabResponse(
                ok: false,
                accepted: false,
                queued: false,
                queuePosition: 0,
                url: normalized,
                preset: targetPreset.rawValue,
                cookiesSynced: 0,
                message: "Unsupported or invalid HTTP/HTTPS URL."
            )
        }

        bridgeRequestsCount += 1
        let sourceLabel = request.browserName ?? request.source ?? "Browser"
        let (syncedCookiePath, syncedCount) = persistExtensionCookies(request.cookies)

        // Only open/focus main window when explicitly opted-in; Menu Bar handles progress silently by default
        if autoBringToFrontOnGrab {
            onActivateWindowRequest?()
        }

        let safeFallbacks = (request.fallbackStreams ?? [])
            .map(YTDLPParser.normalizedURLString)
            .filter { YTDLPParser.isValidSupportedURL($0) && $0 != normalized }

        if stage.isActive {
            let queuedItem = QueuedGrabRequest(
                url: normalized,
                preset: targetPreset,
                sourceLabel: sourceLabel,
                extensionCookiesPath: syncedCookiePath,
                extensionCookieCount: syncedCount,
                extensionBrowserName: request.browserName,
                referer: request.referer,
                userAgent: request.userAgent,
                pageTitle: request.pageTitle,
                fallbackStreams: safeFallbacks
            )
            downloadQueue.append(queuedItem)
            let position = downloadQueue.count
            appendLog(
                level: .info,
                message: "Queued (#\(position)) from \(sourceLabel) [\(targetPreset.shortLabel)]: \(normalized)"
            )
            return BridgeGrabResponse(
                ok: true,
                accepted: true,
                queued: true,
                queuePosition: position,
                url: normalized,
                preset: targetPreset.rawValue,
                cookiesSynced: syncedCount,
                message: "Queued in IZZ Video (#\(position))."
            )
        }

        applyIncomingRequest(
            url: normalized,
            preset: targetPreset,
            extensionCookiesPath: syncedCookiePath,
            cookieCount: syncedCount,
            browserName: request.browserName,
            sourceLabel: sourceLabel,
            referer: request.referer,
            userAgent: request.userAgent,
            pageTitle: request.pageTitle,
            fallbackStreams: safeFallbacks,
            autoStart: request.autoStart ?? true
        )

        return BridgeGrabResponse(
            ok: true,
            accepted: true,
            queued: false,
            queuePosition: 0,
            url: normalized,
            preset: targetPreset.rawValue,
            cookiesSynced: syncedCount,
            message: (request.autoStart ?? true) ? "Downloading in IZZ Video Menu Bar." : "Preview loaded in IZZ Video."
        )
    }

    public func removeQueuedItem(id: UUID) {
        downloadQueue.removeAll { $0.id == id }
    }

    public func clearQueue() {
        downloadQueue.removeAll()
    }

    public func startNextQueuedItemNow() {
        guard !stage.isActive else { return }
        processNextQueuedGrabIfNeeded()
    }

    public func revealHistoryItem(_ item: DownloadHistoryItem) {
        if let path = item.outputPath, FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } else {
            urlInput = item.url
            fetchInfo(force: true)
        }
    }

    public func clearHistory() {
        downloadHistory.removeAll()
        persistHistory()
    }

    public func refreshYtDlpVersion() {
        guard toolPaths.ytDlpAvailable else { return }
        let path = toolPaths.ytDlpPath
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)
        Task { [weak self] in
            let res = try? await ProcessRunner.runBuffered(
                executable: path,
                arguments: ["--version"],
                environment: env,
                handle: ActiveProcessHandle()
            )
            if let data = res?.stdoutData,
               let version = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !version.isEmpty {
                self?.ytDlpVersionText = version
            }
        }
    }

    public func updateYtDlpEngine() {
        guard toolPaths.ytDlpAvailable, !isUpdatingYtDlp else { return }
        isUpdatingYtDlp = true
        let path = toolPaths.ytDlpPath
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)

        Task { [weak self] in
            guard let self else { return }
            defer {
                self.isUpdatingYtDlp = false
                self.refreshYtDlpVersion()
            }
            let res = try? await ProcessRunner.runBuffered(
                executable: path,
                arguments: ["-U"],
                environment: env,
                handle: ActiveProcessHandle()
            )
            if let out = res.flatMap({ String(data: $0.stdoutData, encoding: .utf8) })?.trimmingCharacters(in: .whitespacesAndNewlines),
               !out.isEmpty {
                self.appendLog(level: .info, message: out)
            }
        }
    }

    private func applyIncomingRequest(
        url: String,
        preset: FormatPreset,
        extensionCookiesPath cookiePath: String?,
        cookieCount: Int,
        browserName: String?,
        sourceLabel: String,
        referer: String?,
        userAgent: String?,
        pageTitle: String?,
        fallbackStreams: [String],
        autoStart: Bool
    ) {
        autoFetchTask?.cancel()
        activeFetchHandle?.cancel()
        activeFetchTask?.cancel()
        thumbnailTask?.cancel()

        isApplyingExtensionState = true
        defer { isApplyingExtensionState = false }

        if urlInput != url {
            metadata = nil
            thumbnailImage = nil
        }
        urlInput = url
        selectedPreset = preset
        requestReferer = YTDLPParser.sanitizeHeaderValue(referer)
        requestUserAgent = YTDLPParser.sanitizeHeaderValue(userAgent)
        requestPageTitle = pageTitle
        requestFallbackStreams = fallbackStreams
        fetchErrorMessage = nil
        cookieFallbackNotice = nil
        lastFetchedKey = nil

        if let cookiePath {
            extensionCookiesPath = cookiePath
            let label = browserName ?? "Browser Extension"
            extensionCookiesSummary = "\(label) (\(cookieCount) cookies)"
            appendLog(level: .info, message: "Synced \(cookieCount) cookies from \(label).")
        } else {
            extensionCookiesPath = nil
            extensionCookiesSummary = nil
        }

        appendLog(level: .info, message: "Connected from \(sourceLabel) [\(preset.shortLabel)]: \(url)")

        if autoStart {
            startDownload()
            // Also fetch metadata in parallel for rich title/thumbnail inside Menu Bar Popover while downloading silently!
            fetchSilentPreviewMetadataIfNeeded(url: url)
        } else {
            fetchInfo(force: true)
        }
    }

    private func fetchSilentPreviewMetadataIfNeeded(url: String) {
        guard metadata == nil, toolPaths.ytDlpAvailable else { return }
        let cookieSettings = effectiveCookieSettings()
        let ytDlpPath = toolPaths.ytDlpPath
        let ffmpegLocation = toolPaths.ffmpegDirectoryPath
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: toolPaths.bundledBinDirectory)
        let args = YTDLPParser.buildInfoArguments(
            url: url,
            cookies: cookieSettings.browser,
            cookiesFilePath: cookieSettings.filePath,
            ffmpegLocation: ffmpegLocation,
            referer: requestReferer,
            userAgent: requestUserAgent
        )
        Task { [weak self] in
            guard let res = try? await ProcessRunner.runBuffered(
                executable: ytDlpPath,
                arguments: args,
                environment: env,
                handle: ActiveProcessHandle()
            ), res.exitCode == 0,
                  let parsed = try? YTDLPParser.parseMetadata(from: res.stdoutData) else {
                return
            }
            guard let self, self.urlInput == url else { return }
            self.metadata = parsed
            self.loadThumbnail(from: parsed.thumbnailURL)
        }
    }

    private func processNextQueuedGrabIfNeeded() {
        guard !stage.isActive, !downloadQueue.isEmpty else { return }
        let next = downloadQueue.removeFirst()
        applyIncomingRequest(
            url: next.url,
            preset: next.preset,
            extensionCookiesPath: next.extensionCookiesPath,
            cookieCount: next.extensionCookieCount,
            browserName: next.extensionBrowserName,
            sourceLabel: next.sourceLabel,
            referer: next.referer,
            userAgent: next.userAgent,
            pageTitle: next.pageTitle,
            fallbackStreams: next.fallbackStreams,
            autoStart: true
        )
    }

    private func persistExtensionCookies(_ cookies: [BrowserCookieItem]?) -> (path: String?, count: Int) {
        guard let cookies, !cookies.isEmpty else { return (nil, 0) }
        let dirURL = Self.appSupportDirectoryURL()
        let filename = "extension-cookies-\(UUID().uuidString.prefix(8)).txt"
        let targetURL = dirURL.appendingPathComponent(filename)
        cleanupOldExtensionCookieFiles(in: dirURL)

        do {
            let count = try NetscapeCookieWriter.write(cookies: cookies, toFileURL: targetURL)
            guard count > 0 else { return (nil, 0) }
            return (targetURL.path, count)
        } catch {
            appendLog(level: .warning, message: "Could not save synced extension cookies: \(error.localizedDescription)")
            return (nil, 0)
        }
    }

    private func cleanupOldExtensionCookieFiles(in dirURL: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ) else {
            return
        }
        let cutoff = Date().addingTimeInterval(-3600)
        for fileURL in files where fileURL.lastPathComponent.hasPrefix("extension-cookies-") {
            if fileURL.path == extensionCookiesPath { continue }
            let modDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modDate < cutoff {
                try? fm.removeItem(at: fileURL)
            }
        }
    }

    public static func appSupportDirectoryURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("IZZ Video", isDirectory: true)
    }

    public static func bundledBrowserExtensionDirectory() -> URL? {
        let fm = FileManager.default
        if let resourceURL = Bundle.main.resourceURL {
            let bundled = resourceURL.appendingPathComponent("BrowserExtension", isDirectory: true)
            if fm.fileExists(atPath: bundled.appendingPathComponent("manifest.json").path) {
                return bundled
            }
        }
        let devFolder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("browser-extension", isDirectory: true)
        if fm.fileExists(atPath: devFolder.appendingPathComponent("manifest.json").path) {
            return devFolder
        }
        return nil
    }

    public static func installedExtensionDirectoryURL() -> URL {
        appSupportDirectoryURL().appendingPathComponent("IZZVideo-BrowserExtension", isDirectory: true)
    }

    @discardableResult
    public func installAndRevealBrowserExtension() -> String? {
        guard let sourceDir = Self.bundledBrowserExtensionDirectory() else {
            appendLog(level: .warning, message: "Bundled browser extension files were not found.")
            return nil
        }

        let targetDir = Self.installedExtensionDirectoryURL()
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: targetDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: targetDir.path) {
                try fm.removeItem(at: targetDir)
            }
            try fm.copyItem(at: sourceDir, to: targetDir)

            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(targetDir.path, forType: .string)
            NSWorkspace.shared.activateFileViewerSelecting([targetDir])
            appendLog(level: .info, message: "Prepared browser extension folder at \(targetDir.path)")
            return targetDir.path
        } catch {
            appendLog(level: .error, message: "Failed to prepare extension folder: \(error.localizedDescription)")
            return nil
        }
    }

    public func copyBookmarkletToClipboard() {
        let snippet = "javascript:(function(){location.href='izzvideo://grab?url='+encodeURIComponent(location.href)+'&autostart=1&source=bookmarklet';})();"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(snippet, forType: .string)
        appendLog(level: .info, message: "Copied universal IZZ Video bookmarklet to clipboard.")
    }

    public func clearLogs() {
        logs.removeAll()
    }

    public func copyLogsToClipboard() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let text = logs.map { "[\(formatter.string(from: $0.timestamp))] \($0.message)" }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func persistFolderRouting() {
        if let data = try? JSONEncoder().encode(folderRouting) {
            defaults.set(data, forKey: DefaultsKey.folderRoutingJSON)
        }
    }

    private func persistCustomization() {
        if let data = try? JSONEncoder().encode(customization) {
            defaults.set(data, forKey: DefaultsKey.customizationJSON)
        }
    }

    private static func historyFileURL() -> URL {
        appSupportDirectoryURL().appendingPathComponent("history.json")
    }

    private func loadDownloadHistory() {
        let url = Self.historyFileURL()
        guard let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([DownloadHistoryItem].self, from: data) else {
            return
        }
        downloadHistory = items
    }

    private func recordHistoryItem(
        title: String,
        url: String,
        outputPath: String?,
        presetLabel: String,
        platform: String,
        routingLabel: String
    ) {
        let item = DownloadHistoryItem(
            title: title,
            url: url,
            outputPath: outputPath,
            presetLabel: presetLabel,
            platform: platform,
            routingLabel: routingLabel
        )
        downloadHistory.insert(item, at: 0)
        if downloadHistory.count > 50 {
            downloadHistory = Array(downloadHistory.prefix(50))
        }
        persistHistory()
    }

    private func persistHistory() {
        let url = Self.historyFileURL()
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(downloadHistory) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func updateClipboardMonitorState() {
        clipboardTask?.cancel()
        guard autoMonitorClipboard else { return }
        lastObservedPasteboardCount = NSPasteboard.general.changeCount
        clipboardTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled, let self else { return }
                let count = NSPasteboard.general.changeCount
                if count != self.lastObservedPasteboardCount {
                    self.lastObservedPasteboardCount = count
                    if !self.stage.isActive,
                       let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       clip != self.urlInput,
                       YTDLPParser.isValidSupportedURL(clip),
                       Self.looksLikeMediaHost(clip) {
                        self.urlInput = clip
                        self.fetchInfo(force: true)
                    }
                }
            }
        }
    }

    private static func looksLikeMediaHost(_ urlString: String) -> Bool {
        let lower = urlString.lowercased()
        return ["youtube.com", "youtu.be", "instagram.com", "tiktok.com", "facebook.com", "fb.watch", "x.com", "twitter.com", "vimeo.com", "reddit.com", ".m3u8", ".mp4", ".mpd"].contains { lower.contains($0) }
    }

    private static func parseStderrLines(from data: Data) -> [String] {
        (String(data: data, encoding: .utf8) ?? "")
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func logStderrLines(_ lines: [String]) {
        for line in lines {
            let level: LogLevel = line.contains("ERROR:") ? .error : (line.contains("WARNING:") ? .warning : .info)
            appendLog(level: level, message: line)
        }
    }

    private func handleDownloadOutputLine(_ rawLine: String, preset: FormatPreset) {
        let event = YTDLPParser.parseLine(rawLine)
        switch event {
        case .outputFilePath(let path):
            capturedOutputPath = path
        case .streamDestination(let path, let isAudioHint):
            streamIndex += 1
            capturedOutputPath = path
            if preset.isAudioOnly || isAudioHint {
                currentStreamLabel = streamIndex > 1 ? "Downloading Audio (2/2)…" : "Downloading Audio…"
            } else {
                currentStreamLabel = streamIndex == 1 ? "Downloading Video (1/2)…" : "Downloading Audio (2/2)…"
            }
            progress.stageText = currentStreamLabel
            appendLog(level: .info, message: rawLine)
        case .progress(let percent, let size, let speed, let eta):
            let clamped = min(max(percent, 0), 100)
            progress.fraction = clamped / 100.0
            progress.percentText = clamped == 100 ? "100%" : String(format: "%.1f%%", clamped)
            if let speed { progress.speedText = speed }
            if let eta { progress.etaText = eta }
            if let size { progress.sizeText = size }
            progress.isIndeterminate = false
            progress.stageText = currentStreamLabel
            if let last = logs.last, last.level == .progress {
                logs[logs.count - 1] = LogEntry(level: .progress, message: rawLine)
            } else {
                appendLog(level: .progress, message: rawLine)
            }
        case .postProcess(let stageLabel, let destinationPath):
            if let destinationPath {
                capturedOutputPath = destinationPath
            }
            progress.fraction = 0.99
            progress.percentText = "99%"
            progress.speedText = "--"
            progress.etaText = "00:01"
            progress.isIndeterminate = true
            progress.stageText = stageLabel
            appendLog(level: .info, message: rawLine)
        case .alreadyDownloaded(let path):
            capturedOutputPath = path
            progress.fraction = 1.0
            progress.percentText = "100%"
            progress.isIndeterminate = false
            progress.stageText = "Already downloaded"
            appendLog(level: .info, message: rawLine)
        case .log(let level, let text):
            appendLog(level: level, message: text)
        }
    }

    private func resolveFinalOutputPath() -> String? {
        guard let path = capturedOutputPath, !path.isEmpty else { return nil }
        if FileManager.default.fileExists(atPath: path) {
            return path
        }
        return nil
    }

    private func appendLog(level: LogLevel, message: String) {
        if logs.count >= 500 {
            logs.removeFirst(logs.count - 450)
        }
        logs.append(LogEntry(level: level, message: message))
    }

    private func loadThumbnail(from url: URL?) {
        thumbnailTask?.cancel()
        thumbnailImage = nil
        guard let url else { return }

        thumbnailTask = Task { [weak self] in
            var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
            request.setValue(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Safari/605.1.15",
                forHTTPHeaderField: "User-Agent"
            )
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled else { return }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    return
                }
                if let image = NSImage(data: data) {
                    self?.thumbnailImage = image
                }
            } catch {
                // Ignore transient thumbnail errors
            }
        }
    }
}
