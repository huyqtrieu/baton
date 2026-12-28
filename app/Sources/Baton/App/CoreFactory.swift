import BatonKit
import Foundation

enum CoreFactory {
    static var isPreview: Bool { ProcessInfo.processInfo.environment["BATON_PREVIEW"] == "1" }

    static func make(environment: [String: String] = ProcessInfo.processInfo.environment) -> any Core {
        if environment["BATON_PREVIEW"] == "1" { return PreviewCore() }
        return BatonCLI(executable: Bundle.main.bundleURL.appending(path: "Contents/Helpers/baton"))
    }
}
