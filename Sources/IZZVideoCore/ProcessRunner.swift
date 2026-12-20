import Foundation

public struct BufferedProcessResult: Sendable {
    public let exitCode: Int32
    public let stdoutData: Data
    public let stderrData: Data
}

public final class ActiveProcessHandle: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    public init() {}

    public func attach(_ process: Process) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if cancelled {
            return false
        }
        self.process = process
        return true
    }

    public func cancel() {
        lock.lock()
        cancelled = true
        let proc = process
        lock.unlock()

        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

private final class BufferedCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var stdoutDone = false
    private var stderrDone = false
    private var didExit = false
    private var exitCode: Int32 = -1
    private var resumed = false
    private var continuation: CheckedContinuation<BufferedProcessResult, Error>?

    init(continuation: CheckedContinuation<BufferedProcessResult, Error>) {
        self.continuation = continuation
    }

    func appendStdout(_ chunk: Data) {
        lock.lock()
        stdoutData.append(chunk)
        lock.unlock()
    }

    func appendStderr(_ chunk: Data) {
        lock.lock()
        stderrData.append(chunk)
        lock.unlock()
    }

    func markStdoutDone() {
        lock.lock()
        stdoutDone = true
        let result = readyResultLocked()
        lock.unlock()
        if let result { resume(with: .success(result)) }
    }

    func markStderrDone() {
        lock.lock()
        stderrDone = true
        let result = readyResultLocked()
        lock.unlock()
        if let result { resume(with: .success(result)) }
    }

    func markExited(_ code: Int32) {
        lock.lock()
        didExit = true
        exitCode = code
        let result = readyResultLocked()
        lock.unlock()
        if let result { resume(with: .success(result)) }
    }

    func fail(_ error: Error) {
        lock.lock()
        let cont = takeContinuationLocked()
        lock.unlock()
        cont?.resume(throwing: error)
    }

    private func readyResultLocked() -> BufferedProcessResult? {
        guard stdoutDone && stderrDone && didExit && !resumed else { return nil }
        resumed = true
        return BufferedProcessResult(exitCode: exitCode, stdoutData: stdoutData, stderrData: stderrData)
    }

    private func takeContinuationLocked() -> CheckedContinuation<BufferedProcessResult, Error>? {
        guard !resumed else { return nil }
        resumed = true
        let cont = continuation
        continuation = nil
        return cont
    }

    private func resume(with outcome: Result<BufferedProcessResult, Error>) {
        lock.lock()
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(with: outcome)
    }
}

private final class StreamingCoordinator: @unchecked Sendable {
    private let queue = DispatchQueue(label: "ai.izzedits.IZZVideo.stream")
    private var stdoutBuffer: LineStreamBuffer
    private var stderrBuffer: LineStreamBuffer
    private var stdoutDone = false
    private var stderrDone = false
    private var didExit = false
    private var exitCode: Int32 = -1
    private var resumed = false
    private var continuation: CheckedContinuation<Int32, Error>?

    init(
        continuation: CheckedContinuation<Int32, Error>,
        onLine: @escaping @Sendable (String) -> Void
    ) {
        self.continuation = continuation
        self.stdoutBuffer = LineStreamBuffer(onLine: onLine)
        self.stderrBuffer = LineStreamBuffer(onLine: onLine)
    }

    func handleStdoutChunk(_ chunk: Data, handle: FileHandle) {
        queue.async {
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                self.stdoutBuffer.finish()
                self.stdoutDone = true
                self.maybeFinishLocked()
            } else {
                self.stdoutBuffer.append(chunk)
            }
        }
    }

    func handleStderrChunk(_ chunk: Data, handle: FileHandle) {
        queue.async {
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                self.stderrBuffer.finish()
                self.stderrDone = true
                self.maybeFinishLocked()
            } else {
                self.stderrBuffer.append(chunk)
            }
        }
    }

    func markExited(_ code: Int32) {
        queue.async {
            self.didExit = true
            self.exitCode = code
            self.maybeFinishLocked()
        }
    }

    func fail(_ error: Error) {
        queue.async {
            guard !self.resumed else { return }
            self.resumed = true
            let cont = self.continuation
            self.continuation = nil
            cont?.resume(throwing: error)
        }
    }

    private func maybeFinishLocked() {
        guard stdoutDone && stderrDone && didExit && !resumed else { return }
        resumed = true
        let cont = continuation
        continuation = nil
        cont?.resume(returning: exitCode)
    }
}

private final class LineStreamBuffer: @unchecked Sendable {
    private var buffer = Data()
    private let onLine: @Sendable (String) -> Void

    init(onLine: @escaping @Sendable (String) -> Void) {
        self.onLine = onLine
    }

    func append(_ chunk: Data) {
        buffer.append(chunk)
        drain(flushRemainder: false)
    }

    func finish() {
        drain(flushRemainder: true)
    }

    private func drain(flushRemainder: Bool) {
        while let delimiterIndex = buffer.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
            let lineData = buffer[..<delimiterIndex]
            var nextIndex = buffer.index(after: delimiterIndex)
            if buffer[delimiterIndex] == 0x0D && nextIndex < buffer.endIndex && buffer[nextIndex] == 0x0A {
                nextIndex = buffer.index(after: nextIndex)
            }
            buffer.removeSubrange(..<nextIndex)

            if let text = String(data: lineData, encoding: .utf8) ?? String(data: lineData, encoding: .isoLatin1) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    onLine(trimmed)
                }
            }
        }

        if flushRemainder && !buffer.isEmpty {
            if let text = String(data: buffer, encoding: .utf8) ?? String(data: buffer, encoding: .isoLatin1) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    onLine(trimmed)
                }
            }
            buffer.removeAll()
        }
    }
}

public enum ProcessRunner {
    public static func runBuffered(
        executable: String,
        arguments: [String],
        environment: [String: String] = YTDLPParser.buildEnvironment(),
        handle: ActiveProcessHandle = ActiveProcessHandle()
    ) async throws -> BufferedProcessResult {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let coordinator = BufferedCoordinator(continuation: continuation)
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = environment

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                stdoutPipe.fileHandleForReading.readabilityHandler = { fh in
                    let chunk = fh.availableData
                    if chunk.isEmpty {
                        fh.readabilityHandler = nil
                        coordinator.markStdoutDone()
                    } else {
                        coordinator.appendStdout(chunk)
                    }
                }

                stderrPipe.fileHandleForReading.readabilityHandler = { fh in
                    let chunk = fh.availableData
                    if chunk.isEmpty {
                        fh.readabilityHandler = nil
                        coordinator.markStderrDone()
                    } else {
                        coordinator.appendStderr(chunk)
                    }
                }

                process.terminationHandler = { proc in
                    coordinator.markExited(proc.terminationStatus)
                }

                guard handle.attach(process) else {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    coordinator.fail(CancellationError())
                    return
                }

                do {
                    try process.run()
                } catch {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    coordinator.fail(error)
                }
            }
        } onCancel: {
            handle.cancel()
        }
    }

    public static func runStreaming(
        executable: String,
        arguments: [String],
        environment: [String: String] = YTDLPParser.buildEnvironment(),
        handle: ActiveProcessHandle,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws -> Int32 {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let coordinator = StreamingCoordinator(continuation: continuation, onLine: onLine)
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                process.environment = environment

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                stdoutPipe.fileHandleForReading.readabilityHandler = { fh in
                    let chunk = fh.availableData
                    coordinator.handleStdoutChunk(chunk, handle: fh)
                }

                stderrPipe.fileHandleForReading.readabilityHandler = { fh in
                    let chunk = fh.availableData
                    coordinator.handleStderrChunk(chunk, handle: fh)
                }

                process.terminationHandler = { proc in
                    coordinator.markExited(proc.terminationStatus)
                }

                guard handle.attach(process) else {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    coordinator.fail(CancellationError())
                    return
                }

                do {
                    try process.run()
                } catch {
                    stdoutPipe.fileHandleForReading.readabilityHandler = nil
                    stderrPipe.fileHandleForReading.readabilityHandler = nil
                    coordinator.fail(error)
                }
            }
        } onCancel: {
            handle.cancel()
        }
    }
}
