import Foundation
import Testing
@testable import IZZVideoCore

@Suite("IZZ Video Browser Bridge, Deep Link & Silent Menu Bar Tests")
struct BrowserBridgeTests {
    @Test("Parses izzvideo:// and legacy editsgrab:// deep links across new presets cleanly")
    func deepLinkParsing() throws {
        let url1 = try #require(
            URL(string: "izzvideo://grab?url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3DjNQXAC9IVRw&preset=1080p&autostart=1&source=bookmarklet")
        )
        let req1 = try #require(IZZDeepLink.parse(url1))
        #expect(req1.url == "https://www.youtube.com/watch?v=jNQXAC9IVRw")
        #expect(req1.preset == .hd1080)
        #expect(req1.autoStart == true)

        let url2 = try #require(
            URL(string: "editsgrab://grab?u=https%3A%2F%2Fwww.instagram.com%2Freel%2Fabc%2F&format=prores&autostart=0")
        )
        let req2 = try #require(IZZDeepLink.parse(url2))
        #expect(req2.preset == .proResMOV)
        #expect(req2.autoStart == false)

        let badURL = try #require(URL(string: "izzvideo://grab?url=file:///etc/passwd"))
        #expect(IZZDeepLink.parse(badURL) == nil)
    }

    @Test("Sanitizes and formats Netscape cookies with 0600 permissions")
    func netscapeCookieFormattingAndWrite() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("IZZVideoCookieTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let targetFile = tempDir.appendingPathComponent("cookies.txt")
        let count = try NetscapeCookieWriter.write(
            cookies: [
                BrowserCookieItem(
                    domain: ".instagram.com\r\n",
                    path: "/\t",
                    secure: true,
                    expirationDate: 1900000000,
                    name: "sessionid",
                    value: "abc123\ninjected",
                    httpOnly: true
                )
            ],
            toFileURL: targetFile
        )

        #expect(count == 1)
        let written = try String(contentsOf: targetFile, encoding: .utf8)
        #expect(written.contains("#HttpOnly_.instagram.com\tTRUE\t/\tTRUE\t1900000000\tsessionid\tabc123injected"))
        let attrs = try FileManager.default.attributesOfItem(atPath: targetFile.path)
        #expect((attrs[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }

    @Test("Enforces loopback/extension Origin policy strictly")
    func originValidation() {
        #expect(LocalBridgeOriginPolicy.isAllowedOrigin(nil))
        #expect(LocalBridgeOriginPolicy.isAllowedOrigin("chrome-extension://abcdefghijklmnop"))
        #expect(LocalBridgeOriginPolicy.isAllowedOrigin("http://127.0.0.1:47921"))
        #expect(!LocalBridgeOriginPolicy.isAllowedOrigin("https://evil.example.com"))
    }

    @Test("Serves live HTTP GET /health (IZZ Video 2.0.0) and POST /grab")
    func liveLocalBridgeServerHTTP() async throws {
        let recorder = GrabRecorder()
        let server = LocalBridgeServer(
            port: 0,
            healthProvider: {
                BridgeHealthResponse(
                    ok: true,
                    port: 47921,
                    stage: "idle",
                    percent: 0,
                    activeURL: nil,
                    queueCount: 0,
                    ytDlpAvailable: true,
                    ffmpegAvailable: true
                )
            },
            grabHandler: { request in
                await recorder.record(request)
                return BridgeGrabResponse(
                    ok: true,
                    accepted: true,
                    queued: false,
                    queuePosition: 0,
                    url: request.url,
                    preset: (request.preset ?? .bestMP4).rawValue,
                    cookiesSynced: request.cookies?.count ?? 0,
                    message: "Accepted"
                )
            }
        )

        let port = try await server.start()
        defer { server.stop() }
        #expect(port > 0)

        let healthURL = try #require(URL(string: "http://127.0.0.1:\(port)/health"))
        let (healthData, healthResp) = try await URLSession.shared.data(from: healthURL)
        #expect((healthResp as? HTTPURLResponse)?.statusCode == 200)
        let decodedHealth = try JSONDecoder().decode(BridgeHealthResponse.self, from: healthData)
        #expect(decodedHealth.ok)
        #expect(decodedHealth.app == "IZZ Video")
        #expect(decodedHealth.version == "2.0.0")

        let grabURL = try #require(URL(string: "http://127.0.0.1:\(port)/grab"))
        var extReq = URLRequest(url: grabURL)
        extReq.httpMethod = "POST"
        extReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        extReq.setValue("chrome-extension://fakeextensionid123", forHTTPHeaderField: "Origin")
        extReq.httpBody = try JSONEncoder().encode(
            BrowserGrabRequest(
                url: "https://www.instagram.com/reel/DfsQcfKxO98/",
                preset: .audioWAV,
                autoStart: true,
                source: "connect-video-bar",
                browserName: "Chrome Extension",
                cookies: [BrowserCookieItem(domain: ".instagram.com", name: "ds_user_id", value: "999")]
            )
        )

        let (grabData, grabResp) = try await URLSession.shared.data(for: extReq)
        #expect((grabResp as? HTTPURLResponse)?.statusCode == 200)
        let decodedGrab = try JSONDecoder().decode(BridgeGrabResponse.self, from: grabData)
        #expect(decodedGrab.ok)
        #expect(decodedGrab.preset == "audioWAV")
        #expect(decodedGrab.cookiesSynced == 1)

        var evilReq = URLRequest(url: grabURL)
        evilReq.httpMethod = "POST"
        evilReq.setValue("https://malicious-site.example", forHTTPHeaderField: "Origin")
        evilReq.httpBody = Data("{\"url\":\"https://youtube.com/watch?v=123\"}".utf8)
        let (_, evilResp) = try await URLSession.shared.data(for: evilReq)
        #expect((evilResp as? HTTPURLResponse)?.statusCode == 403)
    }

    @Test("YTDLPService handles Connect Video requests silently by default without activating window")
    @MainActor
    func serviceSilentMenuBarExtensionGrab() {
        let suiteName = "IZZVideoTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = YTDLPService(
            toolPaths: ToolPaths(ytDlpPath: "/nonexistent/yt-dlp", ffmpegPath: "/nonexistent/ffmpeg"),
            defaults: defaults,
            startBrowserBridge: false
        )

        var windowActivatedCount = 0
        service.onActivateWindowRequest = { windowActivatedCount += 1 }
        #expect(service.autoBringToFrontOnGrab == false)

        let response = service.handleIncomingBrowserGrab(
            BrowserGrabRequest(
                url: "https://x.com/izzedits/status/123456",
                preset: .hd1080,
                autoStart: false,
                source: "toolbar-popup",
                browserName: "Chrome Extension",
                cookies: [BrowserCookieItem(domain: ".x.com", name: "auth_token", value: "tok123")]
            )
        )

        #expect(response.ok)
        #expect(response.accepted)
        #expect(windowActivatedCount == 0)
        #expect(service.urlInput == "https://x.com/izzedits/status/123456")
        #expect(service.selectedPreset == .hd1080)
        #expect(YTDLPService.creatorInstagramURL.absoluteString == "https://www.instagram.com/izzedits.ai/")

        if let cookiePath = service.extensionCookiesPath {
            try? FileManager.default.removeItem(atPath: cookiePath)
        }
    }
}

private actor GrabRecorder {
    private(set) var items: [BrowserGrabRequest] = []

    func record(_ item: BrowserGrabRequest) {
        items.append(item)
    }
}
