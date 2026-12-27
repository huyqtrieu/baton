import Foundation
import Synchronization
import Testing

@testable import BatonKit

/// Counts what a stream emits, on its own task.
private final class Counter: Sendable {
    private let seen = Mutex(0)
    private let task = Mutex<Task<Void, Never>?>(nil)
    var count: Int { seen.withLock { $0 } }

    init(_ stream: AsyncStream<Void>) {
        let running = Task { [weak self] in
            for await _ in stream { self?.seen.withLock { $0 += 1 } }
        }
        task.withLock { $0 = running }
    }

    func stop() async {
        let running = task.withLock { $0 }
        running?.cancel()
        await running?.value
    }

    /// Lets late events from the test's own setup pass, then answers the count.
    func settled() async throws -> Int {
        try await Task.sleep(for: .seconds(1))
        return count
    }
}

private struct Folder {
    let url = FileManager.default.temporaryDirectory.appending(path: "baton-watch-\(UUID().uuidString)")
    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    func remove() { try? FileManager.default.removeItem(at: url) }
    func write(_ name: String) throws {
        let file = url.appending(path: name)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(UUID().uuidString.utf8).write(to: file)
    }
    func changes(_ names: [String], tick: Duration = .seconds(60)) -> AsyncStream<Void> {
        BatonCLI(executable: url, environment: nil, directories: names.map { url.appending(path: $0) }, tick: tick).changes()
    }
}

@Test func emitsOnceAtTheStartAndAgainOnAChange() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    try folder.write("state/old.json")
    try folder.write("config/old.json")
    let counter = Counter(folder.changes(["state", "config"]))
    #expect(await eventually(within: .milliseconds(500)) { counter.count >= 1 })
    var before = try await counter.settled()
    try folder.write("state/quota/a1.json")
    #expect(await eventually { counter.count > before })
    before = try await counter.settled()
    try folder.write("config/config.json")
    #expect(await eventually { counter.count > before })
    await counter.stop()
}

@Test func coalescesABurst() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    try folder.write("state/old.json")
    let counter = Counter(folder.changes(["state"]))
    let before = try await counter.settled()
    for i in 0..<100 { try folder.write("state/\(i).json") }
    #expect(await eventually { counter.count > before })
    #expect(try await counter.settled() - before <= 3)
    await counter.stop()
}

@Test func ignoresLocksTemporaryFilesAndNeighbours() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    try folder.write("state/old.json")
    try folder.write("state2/old.json")
    let counter = Counter(folder.changes(["state"]))
    let before = try await counter.settled()
    try folder.write("state/.lock.lock")
    try folder.write("state/config.json.blood-tmp-12")
    try folder.write("state2/new.json")
    #expect(try await counter.settled() == before)
    try folder.write("state/new.json")
    #expect(await eventually { counter.count > before })
    await counter.stop()
}

@Test func noticesDirectoriesCreatedLaterAndCreatedAgain() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    let counter = Counter(folder.changes(["local/state/baton"]))
    for _ in 0..<2 {
        var before = try await counter.settled()
        try folder.write("local/state/baton/a.json")
        #expect(await eventually { counter.count > before })
        before = try await counter.settled()
        try folder.write("local/state/baton/b.json")
        #expect(await eventually { counter.count > before })
        before = try await counter.settled()
        try folder.write("local/state/other/c.json")
        #expect(try await counter.settled() == before)
        try FileManager.default.removeItem(at: folder.url.appending(path: "local"))
    }
    await counter.stop()
}

@Test func emitsAsTimePasses() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    let counter = Counter(folder.changes(["state"], tick: .milliseconds(100)))
    #expect(await eventually { counter.count >= 4 })
    await counter.stop()
}

@Test func stopsWatchingWhenTheStreamEnds() async throws {
    let folder = try Folder()
    defer { folder.remove() }
    try folder.write("state/old.json")
    weak var watcher: Watcher?
    do {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        let made = Watcher(directories: [folder.url.appending(path: "state")], tick: .milliseconds(50), continuation: continuation)
        made.start()
        watcher = made
        let counter = Counter(stream)
        #expect(await eventually { counter.count >= 2 })
        await counter.stop()
    }
    #expect(await eventually { watcher == nil })
}
