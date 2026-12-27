import Foundation

/// One run of a child process, without a shell and without blocking a thread.
/// All state lives on `queue`.
final class Child: @unchecked Sendable {
    struct Result: Sendable {
        var status: Int32
        var output: Data
        var errors: Data
    }

    enum Failure: Error {
        case launch, timedOut
    }

    private static let killDelay = DispatchTimeInterval.seconds(1)

    private let queue = DispatchQueue(label: "baton.child")
    private let process = Process()
    private var channels: [DispatchIO] = []
    private var continuation: CheckedContinuation<Result, any Error>?
    private var stopped: (any Error)?
    private var deadline: DispatchWorkItem?
    private var result = Result(status: 0, output: Data(), errors: Data())
    /// Exit, end of output and end of errors.
    private var awaited = 3

    private init() {}

    /// Writes `input` to stdin and closes it; `nil` gives an empty stdin.
    /// Cancelling the task, or passing `timeout`, terminates the child.
    static func run(
        _ executable: URL, _ arguments: [String], environment: [String: String]?, input: Data?, timeout: Duration
    ) async throws -> Result {
        let child = Child()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                child.queue.async {
                    child.continuation = continuation
                    child.start(executable, arguments, environment, input, timeout)
                }
            }
        } onCancel: {
            child.queue.async { child.stop(CancellationError()) }
        }
    }

    private func start(_ executable: URL, _ arguments: [String], _ environment: [String: String]?, _ input: Data?, _ timeout: Duration) {
        if let stopped { return finish(.failure(stopped)) }
        let output = Pipe()
        let errors = Pipe()
        let stdin = input.map { _ in Pipe() }
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        process.standardInput = stdin ?? FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        process.terminationHandler = { [self] ended in
            let status = ended.terminationStatus
            queue.async { [self] in
                result.status = status
                arrived()
            }
        }
        do { try process.run() } catch { return finish(.failure(Failure.launch)) }

        read(output.fileHandleForReading) { $0.result.output.append(contentsOf: $1) }
        read(errors.fileHandleForReading) { $0.result.errors.append(contentsOf: $1) }
        if let input, let stdin { write(input, to: stdin.fileHandleForWriting) }

        let deadline = DispatchWorkItem { [weak self] in self?.stop(Failure.timedOut) }
        self.deadline = deadline
        queue.asyncAfter(deadline: .now() + timeout.seconds, execute: deadline)
    }

    private func open(_ handle: FileHandle) -> DispatchIO {
        // The handle owns the descriptor, so it must live as long as the channel.
        let channel = DispatchIO(type: .stream, fileDescriptor: handle.fileDescriptor, queue: queue) { _ in try? handle.close() }
        channels.append(channel)
        return channel
    }

    private func read(_ handle: FileHandle, into append: @escaping (Child, DispatchData) -> Void) {
        open(handle).read(offset: 0, length: .max, queue: queue) { [self] done, data, _ in
            if let data { append(self, data) }
            if done { arrived() }
        }
    }

    private func write(_ input: Data, to handle: FileHandle) {
        // A child that exits without reading must give an error here, not a SIGPIPE that ends the app.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        let channel = open(handle)
        channel.write(offset: 0, data: input.withUnsafeBytes { DispatchData(bytes: $0) }, queue: queue) { done, _, _ in
            if done { channel.close() }
        }
    }

    private func arrived() {
        awaited -= 1
        if awaited == 0 { finish(.success(result)) }
    }

    private func stop(_ reason: any Error) {
        guard stopped == nil else { return }
        stopped = reason
        guard continuation != nil else { return }
        if process.isRunning {
            process.terminate()
            queue.asyncAfter(deadline: .now() + Self.killDelay) { [process] in
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
        finish(.failure(reason))
    }

    /// Does not wait for the pipes: a grandchild may keep them open.
    private func finish(_ outcome: Swift.Result<Result, any Error>) {
        guard let continuation else { return }
        self.continuation = nil
        deadline?.cancel()
        for channel in channels { channel.close(flags: .stop) }
        channels = []
        continuation.resume(with: outcome)
    }
}

extension Duration {
    var seconds: Double { self / .seconds(1) }
}
