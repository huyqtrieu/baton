import Foundation

@testable import BatonKit

/// A temporary directory with an sh script standing in for the `baton` binary.
final class FakeBaton: Sendable {
    let dir: URL
    var executable: URL { dir.appending(path: "baton") }

    /// Every run records its arguments and stdin before `body` runs.
    static let record = """
        for a in "$@"; do printf '%s\\n' "$a"; done > "$0.args"
        cat > "$0.stdin"

        """

    init(_ body: String = "", recording: Bool = true) throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "baton-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let script = "#!/bin/sh\n" + (recording ? Self.record : "") + body + "\n"
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    }

    deinit { try? FileManager.default.removeItem(at: dir) }

    func cli(timeout: Duration = .seconds(15)) -> BatonCLI {
        BatonCLI(executable: executable, environment: nil, directories: [dir], timeout: timeout)
    }

    var arguments: [String] {
        get throws { try text("baton.args").split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init) }
    }

    var stdin: String { get throws { try text("baton.stdin") } }

    func text(_ name: String) throws -> String {
        try String(contentsOf: dir.appending(path: name), encoding: .utf8)
    }
}

/// Polls until `condition` holds; false when it never does.
func eventually(within limit: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit
    while ContinuousClock.now < end {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}
