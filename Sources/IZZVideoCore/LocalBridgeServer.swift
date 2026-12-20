import Foundation
import Network

/// Parsed HTTP/1.1 request envelope handled by the local browser bridge.
public struct BridgeHTTPRequest: Sendable, Equatable {
    public let method: String
    public let path: String
    public let headers: [String: String]
    public let body: Data
}

/// Errors produced by HTTP framing or listener startup in `LocalBridgeServer`.
public enum LocalBridgeError: LocalizedError, Sendable {
    case invalidPort
    case payloadTooLarge
    case badRequest(String)
    case listenerFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidPort:
            return "Invalid localhost bridge port."
        case .payloadTooLarge:
            return "Request payload exceeds 2 MB safety limit."
        case .badRequest(let detail):
            return detail
        case .listenerFailed(let detail):
            return "Local browser bridge failed: \(detail)"
        }
    }
}

/// Loopback-only HTTP server enabling zero-prompt communication from Chrome/Brave/Arc/Edge extensions.
public final class LocalBridgeServer: @unchecked Sendable {
    public static let defaultPort: UInt16 = 47921
    public static let maxRequestBytes = 2 * 1024 * 1024
    private static let headerDelimiter = Data("\r\n\r\n".utf8)

    private let requestedPort: UInt16
    private let healthProvider: @Sendable () async -> BridgeHealthResponse
    private let grabHandler: @Sendable (BrowserGrabRequest) async -> BridgeGrabResponse
    private let queue = DispatchQueue(label: "ai.izzedits.IZZVideo.LocalBridgeServer")

    private let lock = NSLock()
    private var listener: NWListener?
    private var activePort: UInt16 = 0
    private var listeningState: Bool = false

    public init(
        port: UInt16 = LocalBridgeServer.defaultPort,
        healthProvider: @escaping @Sendable () async -> BridgeHealthResponse,
        grabHandler: @escaping @Sendable (BrowserGrabRequest) async -> BridgeGrabResponse
    ) {
        self.requestedPort = port
        self.healthProvider = healthProvider
        self.grabHandler = grabHandler
    }

    deinit {
        stop()
    }

    public var currentPort: UInt16 {
        lock.withLock { activePort }
    }

    public var isListening: Bool {
        lock.withLock { listeningState }
    }

    /// Starts the loopback TCP listener on 127.0.0.1 and resolves once ready with the bound port.
    @discardableResult
    public func start() async throws -> UInt16 {
        stop()

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let endpointPort: NWEndpoint.Port = requestedPort == 0
            ? .any
            : (NWEndpoint.Port(rawValue: requestedPort) ?? .any)
        params.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: .ipv4(.loopback),
            port: endpointPort
        )

        let nwListener = try NWListener(using: params)
        lock.withLock {
            listener = nwListener
        }

        return try await withCheckedThrowingContinuation { continuation in
            let resumeGate = ResumeOnceGate<UInt16>()

            nwListener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }

            nwListener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    let bound = nwListener.port?.rawValue ?? self.requestedPort
                    self.lock.withLock {
                        self.activePort = bound
                        self.listeningState = true
                    }
                    resumeGate.resumeOnce(with: .success(bound), continuation: continuation)
                case .failed(let error):
                    self.lock.withLock {
                        self.listeningState = false
                        self.activePort = 0
                    }
                    resumeGate.resumeOnce(
                        with: .failure(LocalBridgeError.listenerFailed(error.localizedDescription)),
                        continuation: continuation
                    )
                case .cancelled:
                    self.lock.withLock {
                        self.listeningState = false
                        self.activePort = 0
                    }
                    resumeGate.resumeOnce(
                        with: .failure(LocalBridgeError.listenerFailed("Listener cancelled")),
                        continuation: continuation
                    )
                default:
                    break
                }
            }

            nwListener.start(queue: queue)
        }
    }

    /// Stops the loopback listener if active.
    public func stop() {
        let currentListener = lock.withLock { () -> NWListener? in
            let current = listener
            listener = nil
            listeningState = false
            activePort = 0
            return current
        }

        currentListener?.cancel()
    }

    /// Parses one complete HTTP/1.1 request if the headers and Content-Length body have arrived.
    public static func tryExtractRequest(from buffer: Data) throws -> BridgeHTTPRequest? {
        if buffer.count > maxRequestBytes {
            throw LocalBridgeError.payloadTooLarge
        }

        guard let headerRange = buffer.range(of: headerDelimiter) else {
            return nil
        }

        let headData = buffer.subdata(in: buffer.startIndex..<headerRange.lowerBound)
        guard let headString = String(data: headData, encoding: .utf8) else {
            throw LocalBridgeError.badRequest("Invalid UTF-8 HTTP header")
        }

        let lines = headString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            throw LocalBridgeError.badRequest("Empty HTTP request line")
        }

        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else {
            throw LocalBridgeError.badRequest("Malformed HTTP request line")
        }

        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])
        let path = rawTarget.split(separator: "?", maxSplits: 1).first.map(String.init) ?? "/"

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        if contentLength < 0 || contentLength > maxRequestBytes {
            throw LocalBridgeError.payloadTooLarge
        }

        let bodyStart = headerRange.upperBound
        let neededCount = bodyStart + contentLength
        guard buffer.count >= neededCount else {
            return nil
        }

        let body = contentLength > 0
            ? buffer.subdata(in: bodyStart..<neededCount)
            : Data()

        return BridgeHTTPRequest(method: method, path: path, headers: headers, body: body)
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveNextChunk(on: connection, buffer: Data())
    }

    private func receiveNextChunk(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }

            if error != nil {
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }

            do {
                if let request = try Self.tryExtractRequest(from: accumulated) {
                    self.handleHTTPRequest(request, on: connection)
                    return
                }
            } catch let bridgeError as LocalBridgeError {
                switch bridgeError {
                case .payloadTooLarge:
                    self.sendError(status: 413, reason: "Payload Too Large", message: bridgeError.localizedDescription, origin: nil, on: connection)
                default:
                    self.sendError(status: 400, reason: "Bad Request", message: bridgeError.localizedDescription, origin: nil, on: connection)
                }
                return
            } catch {
                self.sendError(status: 400, reason: "Bad Request", message: error.localizedDescription, origin: nil, on: connection)
                return
            }

            if isComplete || accumulated.count >= Self.maxRequestBytes {
                self.sendError(status: 400, reason: "Bad Request", message: "Incomplete HTTP request", origin: nil, on: connection)
                return
            }

            self.receiveNextChunk(on: connection, buffer: accumulated)
        }
    }

    private func handleHTTPRequest(_ request: BridgeHTTPRequest, on connection: NWConnection) {
        let origin = request.headers["origin"]
        guard LocalBridgeOriginPolicy.isAllowedOrigin(origin) else {
            sendError(
                status: 403,
                reason: "Forbidden",
                message: "Origin is not permitted to access IZZ Video local bridge.",
                origin: nil,
                on: connection
            )
            return
        }

        if request.method == "OPTIONS" {
            sendHTTPResponse(status: 204, reason: "No Content", body: Data(), origin: origin, on: connection)
            return
        }

        if request.method == "GET" && request.path == "/health" {
            Task { [healthProvider] in
                let payload = await healthProvider()
                let encoded = (try? JSONEncoder().encode(payload)) ?? Data("{}".utf8)
                self.sendHTTPResponse(status: 200, reason: "OK", body: encoded, origin: origin, on: connection)
            }
            return
        }

        if request.method == "POST" && request.path == "/grab" {
            do {
                let decoded = try JSONDecoder().decode(BrowserGrabRequest.self, from: request.body)
                let normalizedURL = YTDLPParser.normalizedURLString(decoded.url)
                guard YTDLPParser.isValidSupportedURL(normalizedURL) else {
                    sendError(
                        status: 400,
                        reason: "Bad Request",
                        message: "Unsupported or invalid HTTP/HTTPS URL.",
                        origin: origin,
                        on: connection
                    )
                    return
                }

                let sanitized = BrowserGrabRequest(
                    url: normalizedURL,
                    preset: decoded.preset,
                    autoStart: decoded.autoStart,
                    source: decoded.source,
                    browserName: decoded.browserName,
                    cookies: decoded.cookies,
                    referer: decoded.referer,
                    userAgent: decoded.userAgent,
                    pageTitle: decoded.pageTitle,
                    fallbackStreams: decoded.fallbackStreams
                )

                Task { [grabHandler] in
                    let result = await grabHandler(sanitized)
                    let encoded = (try? JSONEncoder().encode(result)) ?? Data("{}".utf8)
                    self.sendHTTPResponse(status: 200, reason: "OK", body: encoded, origin: origin, on: connection)
                }
            } catch {
                sendError(
                    status: 400,
                    reason: "Bad Request",
                    message: "Invalid JSON request body.",
                    origin: origin,
                    on: connection
                )
            }
            return
        }

        sendError(
            status: 404,
            reason: "Not Found",
            message: "Route not found on IZZ Video local bridge.",
            origin: origin,
            on: connection
        )
    }

    private func sendError(
        status: Int,
        reason: String,
        message: String,
        origin: String?,
        on connection: NWConnection
    ) {
        let payload: [String: Any] = ["ok": false, "error": message]
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{\"ok\":false}".utf8)
        sendHTTPResponse(status: status, reason: reason, body: data, origin: origin, on: connection)
    }

    private func sendHTTPResponse(
        status: Int,
        reason: String,
        body: Data,
        origin: String?,
        on connection: NWConnection
    ) {
        var headers = [
            "HTTP/1.1 \(status) \(reason)",
            "Content-Type: application/json; charset=utf-8",
            "Content-Length: \(body.count)",
            "Cache-Control: no-store",
            "Connection: close"
        ]

        if let origin, !origin.isEmpty, LocalBridgeOriginPolicy.isAllowedOrigin(origin) {
            headers.append("Access-Control-Allow-Origin: \(origin)")
            headers.append("Vary: Origin")
            headers.append("Access-Control-Allow-Methods: GET, POST, OPTIONS")
            headers.append("Access-Control-Allow-Headers: Content-Type")
        }

        var raw = Data((headers.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        raw.append(body)

        connection.send(content: raw, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

private final class ResumeOnceGate<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false

    func resumeOnce(with result: Result<T, Error>, continuation: CheckedContinuation<T, Error>) {
        let shouldResume = lock.withLock { () -> Bool in
            let first = !finished
            finished = true
            return first
        }

        if shouldResume {
            continuation.resume(with: result)
        }
    }
}
