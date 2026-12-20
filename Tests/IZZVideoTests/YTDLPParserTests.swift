import Foundation
import Testing
@testable import IZZVideoCore

@Suite("YTDLPParser, Routing & Customization Tests")
struct YTDLPParserTests {
    @Test("Builds Premiere Pro Ready Best MP4, 1080p HD, ProRes MOV, Audio WAV/MP3/FLAC arguments")
    func presetArguments() {
        let bestArgs = YTDLPParser.buildDownloadArguments(
            url: "https://www.youtube.com/watch?v=jNQXAC9IVRw",
            preset: .bestMP4,
            cookies: .chrome,
            outputDirectory: "/Users/test/Downloads",
            ffmpegLocation: "/opt/homebrew/bin"
        )
        #expect(bestArgs.contains("-f"))
        #expect(bestArgs.contains("--merge-output-format"))
        #expect(bestArgs.contains("mp4"))
        #expect(bestArgs.contains("--cookies-from-browser"))
        #expect(bestArgs.contains("chrome"))
        #expect(bestArgs.contains("-N"))

        let proresArgs = YTDLPParser.buildDownloadArguments(
            url: "https://www.youtube.com/watch?v=jNQXAC9IVRw",
            preset: .proResMOV,
            cookies: .none,
            outputDirectory: "/Users/test/Downloads"
        )
        #expect(proresArgs.contains("--recode-video"))
        #expect(proresArgs.contains("mov"))

        let wavArgs = YTDLPParser.buildDownloadArguments(
            url: "https://x.com/user/status/123",
            preset: .audioWAV,
            cookies: .none,
            outputDirectory: "/Volumes/SSD/Audio"
        )
        #expect(wavArgs.contains("-x"))
        #expect(wavArgs.contains("wav"))
        #expect(!wavArgs.contains("--cookies-from-browser"))
    }

    @Test("Builds clip trim, keyframe cut, SponsorBlock, subtitle, and thumbnail flags cleanly")
    func creatorCustomizationArguments() {
        let cust = DownloadCustomization(
            trimEnabled: true,
            trimStart: "1:15",
            trimEnd: "00:03:00",
            forceKeyframeCut: true,
            sponsorBlock: .removeSponsors,
            subtitles: .embedSRT,
            embedChapters: true,
            embedMetadata: true,
            alsoSaveThumbnail: true,
            concurrentFragments: 8,
            filenameTemplatePreset: .channelTitle
        )
        let args = YTDLPParser.buildDownloadArguments(
            url: "https://www.youtube.com/watch?v=jNQXAC9IVRw",
            preset: .hd1080,
            cookies: .none,
            outputDirectory: "/Users/test/1080p",
            customization: cust
        )

        #expect(args.contains("-N"))
        #expect(args.contains("8"))
        #expect(args.contains("--download-sections"))
        #expect(args.contains("*00:01:15-00:03:00"))
        #expect(args.contains("--force-keyframes-at-cuts"))
        #expect(args.contains("--sponsorblock-remove"))
        #expect(args.contains("sponsor"))
        #expect(args.contains("--embed-subs"))
        #expect(args.contains("--embed-chapters"))
        #expect(args.contains("--embed-metadata"))
        #expect(args.contains("--write-thumbnail"))
        #expect(args.contains("%(uploader,channel|Creator)s - %(title).160B.%(ext)s"))
    }

    @Test("Routes 4K, 1080p, General Video, Audio, and Thumbnails to configured folders")
    func folderRoutingResolution() throws {
        var config = FolderRoutingConfig(
            smartRoutingEnabled: true,
            defaultFolder: "/Users/test/Downloads",
            folder4K: "/Volumes/SSD/4K",
            folder1080p: "/Volumes/SSD/1080p",
            folderGeneralVideo: "/Volumes/SSD/Videos",
            folderAudio: "/Volumes/SSD/Audio",
            folderThumbnails: "/Volumes/SSD/Thumbs"
        )

        let meta4k = VideoMetadata(
            id: "1",
            title: "Test 4K",
            durationSeconds: 30,
            durationDisplay: "0:30",
            thumbnailURL: nil,
            uploader: "IZZ",
            platform: "YouTube",
            resolutionLabel: "4K (2160p)",
            maxHeight: 2160,
            webpageURL: "https://youtube.com/watch?v=1",
            isLive: false
        )

        let r4k = config.resolvedDestination(for: .maxQuality, metadata: meta4k)
        #expect(r4k.category == .video4K)
        #expect(r4k.path == "/Volumes/SSD/4K")

        let r1080 = config.resolvedDestination(for: .hd1080, metadata: meta4k)
        #expect(r1080.category == .video1080p)
        #expect(r1080.path == "/Volumes/SSD/1080p")

        let rAudio = config.resolvedDestination(for: .audioWAV, metadata: meta4k)
        #expect(rAudio.category == .audio)
        #expect(rAudio.path == "/Volumes/SSD/Audio")

        #expect(config.resolvedThumbnailDirectory() == "/Volumes/SSD/Thumbs")

        config.smartRoutingEnabled = false
        let fallback = config.resolvedDestination(for: .maxQuality, metadata: meta4k)
        #expect(fallback.path == "/Users/test/Downloads")
    }

    @Test("Validates supported URLs cleanly")
    func urlValidation() {
        #expect(YTDLPParser.isValidSupportedURL("https://www.youtube.com/watch?v=jNQXAC9IVRw"))
        #expect(YTDLPParser.isValidSupportedURL("  https://instagram.com/izzedits.ai/  "))
        #expect(!YTDLPParser.isValidSupportedURL("not a url"))
        #expect(!YTDLPParser.isValidSupportedURL("file:///Users/test/video.mp4"))
        #expect(!YTDLPParser.isValidSupportedURL("https://localhost"))
    }

    @Test("Parses rich yt-dlp metadata JSON including codecs, fps, chapters & resolutions")
    func metadataParsing() throws {
        let json = """
        {
          "id": "jNQXAC9IVRw",
          "title": "Me at the zoo",
          "duration": 19,
          "thumbnail": "https://i.ytimg.com/vi/jNQXAC9IVRw/hqdefault.jpg",
          "uploader": "jawed",
          "extractor_key": "Youtube",
          "upload_date": "20050423",
          "chapters": [{"title": "Intro"}, {"title": "End"}],
          "formats": [
            {"height": 1080, "fps": 60, "vcodec": "avc1.640028", "acodec": "none", "filesize": 10485760},
            {"height": 2160, "fps": 60, "vcodec": "vp09.00.51", "acodec": "none", "filesize": 52428800}
          ],
          "webpage_url": "https://www.youtube.com/watch?v=jNQXAC9IVRw"
        }
        """.data(using: .utf8)!

        let meta = try YTDLPParser.parseMetadata(from: json)
        #expect(meta.id == "jNQXAC9IVRw")
        #expect(meta.title == "Me at the zoo")
        #expect(meta.durationDisplay == "0:19")
        #expect(meta.platform == "YouTube")
        #expect(meta.maxHeight == 2160)
        #expect(meta.fps == 60)
        #expect(meta.videoCodec == "VP9")
        #expect(meta.chapterCount == 2)
        #expect(meta.availableResolutions == ["4K", "1080p"])
        #expect(meta.resolutionLabel == "4K (2160p)")
    }

    @Test("Parses progress, merge, SponsorBlock, ProRes convert, and output markers")
    func stdoutProgressParsing() {
        let dl = YTDLPParser.parseLine("[download]  45.2% of   12.34MiB at    3.45MiB/s ETA 00:02")
        #expect(dl == .progress(percent: 45.2, size: "12.34MiB", speed: "3.45MiB/s", eta: "00:02"))

        let sb = YTDLPParser.parseLine("[SponsorBlock] Removing 1 segment")
        #expect(sb == .postProcess(stageLabel: "Applying SponsorBlock cuts…", destinationPath: nil))

        let marker = YTDLPParser.parseLine("__IZZVIDEO_PATH__:/Users/test/Downloads/Final.mp4")
        #expect(marker == .outputFilePath("/Users/test/Downloads/Final.mp4"))

        let legacyMarker = YTDLPParser.parseLine("__EDITSGRAB_PATH__:/Users/test/Downloads/Legacy.mp4")
        #expect(legacyMarker == .outputFilePath("/Users/test/Downloads/Legacy.mp4"))
    }
}
