import CoreServices
import Foundation

/// Emits when something changes under `directories`, which may not exist yet, and every `tick`.
/// All state lives on `queue`. The stream owns the watcher and stops it when it ends.
final class Watcher: @unchecked Sendable {
    /// Changes closer together than this are reported once.
    private static let window = DispatchTimeInterval.milliseconds(300)

    private let directories: [URL]
    private let tick: Duration
    private let continuation: AsyncStream<Void>.Continuation
    private let queue = DispatchQueue(label: "baton.watcher")
    private var timer: (any DispatchSourceTimer)?
    private var events: FSEventStreamRef?
    private var targets: [Target] = []
    private var pending = false
    private var stopped = false

    init(directories: [URL], tick: Duration, continuation: AsyncStream<Void>.Continuation) {
        self.directories = directories
        self.tick = tick
        self.continuation = continuation
    }

    func start() {
        continuation.yield()
        continuation.onTermination = { [self] _ in queue.async { [self] in stop() } }
        queue.async { [self] in
            guard !stopped else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + tick.seconds, repeating: tick.seconds)
            timer.setEventHandler { [weak self] in self?.continuation.yield() }
            timer.activate()
            self.timer = timer
            watch()
        }
    }

    private func stop() {
        stopped = true
        timer?.cancel()
        timer = nil
        unwatch()
    }

    private func watch() {
        // A directory can appear between looking for it and watching, so look again afterwards.
        repeat {
            unwatch()
            targets = directories.map(Target.init)
            openEvents()
        } while targets != directories.map(Target.init)
    }

    private func openEvents() {
        // Unretained is safe: the stream is invalidated on this queue before the watcher goes away.
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            let flags = Array(UnsafeBufferPointer(start: flags, count: count))
            Unmanaged<Watcher>.fromOpaque(info).takeUnretainedValue().handle(Array(zip(paths, flags)))
        }
        guard
            let stream = FSEventStreamCreate(
                nil, callback, &context, Array(Set(targets.map(\.anchor))) as CFArray,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.05, FSEventStreamCreateFlags(flags))
        else { return }
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        events = stream
    }

    private func unwatch() {
        guard let events else { return }
        FSEventStreamStop(events)
        FSEventStreamInvalidate(events)
        FSEventStreamRelease(events)
        self.events = nil
    }

    private func handle(_ changes: [(path: String, flags: FSEventStreamEventFlags)]) {
        guard !stopped else { return }
        let moved = targets != directories.map(Target.init)
        if moved { watch() }
        if moved || changes.contains(where: isRelevant) { emitSoon() }
    }

    private func isRelevant(_ path: String, _ flags: FSEventStreamEventFlags) -> Bool {
        // After a dropped event or a moved root, the path does not say what changed.
        let vague = kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged
        if flags & FSEventStreamEventFlags(vague) != 0 { return true }
        let name = (path as NSString).lastPathComponent
        if name == ".lock.lock" || name.contains(".blood-tmp-") { return false }
        return targets.contains { path == $0.path || path.hasPrefix($0.path + "/") }
    }

    private func emitSoon() {
        guard !pending else { return }
        pending = true
        queue.asyncAfter(deadline: .now() + Self.window) { [weak self] in
            guard let self else { return }
            pending = false
            continuation.yield()
        }
    }
}

/// A directory to watch, with symbolic links resolved the way FSEvents reports paths.
private struct Target: Equatable {
    /// Where the directory is, or will be.
    var path: String
    /// The directory itself, or its closest parent that exists.
    var anchor: String

    init(_ directory: URL) {
        var existing = directory.standardizedFileURL.path(percentEncoded: false)
        var missing: [String] = []
        while true {
            if let real = realpath(existing, nil) {
                defer { free(real) }
                anchor = String(cString: real)
                path = missing.reversed().reduce(anchor) { ($0 as NSString).appendingPathComponent($1) }
                return
            }
            missing.append((existing as NSString).lastPathComponent)
            existing = (existing as NSString).deletingLastPathComponent
        }
    }
}
