import Foundation
import Testing
@testable import IZZVideoCore

@Suite("Standalone Bundled yt-dlp & ffmpeg Integration Tests")
struct YTDLPIntegrationTests {
    private let testVideoURL = "https://www.youtube.com/watch?v=jNQXAC9IVRw"

    @Test("ToolPaths resolves standalone universal yt-dlp, ffmpeg, ffprobe, and deno")
    func locatesStandaloneBundledBinaries() {
        let paths = ToolPaths()
        #expect(paths.isStandaloneBundled)
        #expect(paths.ytDlpAvailable)
        #expect(paths.ffmpegAvailable)
        #expect(paths.ffprobeAvailable)
        #expect(paths.denoAvailable)
    }

    @Test("Invokes standalone bundled yt-dlp to fetch live metadata JSON")
    func liveFetchMetadata() async throws {
        let paths = ToolPaths()
        let args = YTDLPParser.buildInfoArguments(
            url: testVideoURL,
            cookies: .none,
            ffmpegLocation: paths.ffmpegDirectoryPath
        )
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: paths.bundledBinDirectory)

        let result = try await ProcessRunner.runBuffered(
            executable: paths.ytDlpPath,
            arguments: args,
            environment: env
        )

        #expect(result.exitCode == 0)
        let meta = try YTDLPParser.parseMetadata(from: result.stdoutData)
        #expect(meta.id == "jNQXAC9IVRw")
        #expect(meta.title == "Me at the zoo")
        #expect(meta.durationDisplay == "0:19")
        #expect(meta.platform == "YouTube")
        #expect(meta.thumbnailURL != nil)
    }

    @Test("Invokes standalone bundled yt-dlp + ffmpeg + ffprobe to download Best MP4 and Audio WAV")
    func liveDownloadMP4AndWAV() async throws {
        let paths = ToolPaths()
        let env = YTDLPParser.buildEnvironment(additionalBinDirectory: paths.bundledBinDirectory)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EditsGrabTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        final class LineCollector: @unchecked Sendable {
            private let lock = NSLock()
            var lines: [String] = []
            func append(_ s: String) {
                lock.lock()
                lines.append(s)
                lock.unlock()
            }
        }

        let mp4Args = YTDLPParser.buildDownloadArguments(
            url: testVideoURL,
            preset: .bestMP4,
            cookies: .none,
            outputDirectory: tempDir.path,
            ffmpegLocation: paths.ffmpegDirectoryPath
        )

        let mp4Collector = LineCollector()
        let mp4Exit = try await ProcessRunner.runStreaming(
            executable: paths.ytDlpPath,
            arguments: mp4Args,
            environment: env,
            handle: ActiveProcessHandle()
        ) { line in
            mp4Collector.append(line)
        }

        #expect(mp4Exit == 0)
        let mp4Events = mp4Collector.lines.map(YTDLPParser.parseLine)
        let hasProgressEvent = mp4Events.contains {
            if case .progress = $0 { return true }
            return false
        }
        let mp4OutputPath = mp4Events.compactMap { event -> String? in
            if case .outputFilePath(let path) = event { return path }
            return nil
        }.last

        #expect(hasProgressEvent)
        #expect(mp4OutputPath != nil)
        if let mp4OutputPath {
            #expect(mp4OutputPath.hasSuffix(".mp4"))
            #expect(FileManager.default.fileExists(atPath: mp4OutputPath))
        }

        let wavArgs = YTDLPParser.buildDownloadArguments(
            url: testVideoURL,
            preset: .audioWAV,
            cookies: .none,
            outputDirectory: tempDir.path,
            ffmpegLocation: paths.ffmpegDirectoryPath
        )

        let wavCollector = LineCollector()
        let wavExit = try await ProcessRunner.runStreaming(
            executable: paths.ytDlpPath,
            arguments: wavArgs,
            environment: env,
            handle: ActiveProcessHandle()
        ) { line in
            wavCollector.append(line)
        }

        #expect(wavExit == 0)
        let wavEvents = wavCollector.lines.map(YTDLPParser.parseLine)
        let wavOutputPath = wavEvents.compactMap { event -> String? in
            if case .outputFilePath(let path) = event { return path }
            return nil
        }.last

        #expect(wavOutputPath != nil)
        if let wavOutputPath {
            #expect(wavOutputPath.hasSuffix(".wav"))
            #expect(FileManager.default.fileExists(atPath: wavOutputPath))
        }
    }

    @Test("YTDLPService automatically falls back to direct mode when Chrome cookies fail locally")
    @MainActor
    func serviceAutoFallbackWhenChromeCookiesBlocked() async throws {
        let suiteName = "ai.izzedits.IZZVideo.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = YTDLPService(defaults: defaults)
        service.cookieBrowser = .chrome
        service.urlInput = "https://youtu.be/SJVmeJaS44s?si=-gd0o_C64qossHfy"
        service.fetchInfo(force: true)

        for _ in 0..<120 {
            if !service.isFetchingInfo && (service.metadata != nil || service.fetchErrorMessage != nil) {
                break
            }
            try await Task.sleep(for: .milliseconds(250))
        }

        #expect(service.fetchErrorMessage == nil)
        #expect(service.metadata != nil)
        #expect(service.metadata?.title.contains("Harry Potter") == true)
    }
}
