import BatonKit
import Foundation

enum CoreFactory {
    static func make(environment: [String: String] = ProcessInfo.processInfo.environment) -> any Core {
        if environment["BATON_PREVIEW"] == "1" { return PreviewCore() }
        let helper = Bundle.main.bundleURL.appending(path: "Contents/Helpers/baton")
        // >>> AFTER THE MERGE: replace the next line with `return BatonCLI(executable: helper)`
        // >>> and delete MissingCore below.
        return MissingCore(helper: helper)
    }
}

/// Stands in for BatonCLI, which is built on another branch: every call says so.
private struct MissingCore: Core {
    let helper: URL
    private var problem: CoreError { CoreError("Bản này chưa nối với lõi Baton.") }

    func status() async throws -> Status { throw problem }
    func changes() -> AsyncStream<Void> { AsyncStream { $0.yield() } }
    func use(_ id: String) async throws { throw problem }
    func add(name: String, kind: AccountKind, secret: String, created: Date?) async throws { throw problem }
    func replaceSecret(of id: String, with secret: String) async throws { throw problem }
    func rename(_ id: String, to name: String) async throws { throw problem }
    func remove(_ id: String) async throws { throw problem }
    func setWarning(left: Int) async throws { throw problem }
    func setAuto(on: Bool, left: Int?) async throws { throw problem }
}
