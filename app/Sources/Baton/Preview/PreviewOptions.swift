import Foundation

/// Opens a sheet or the settings at launch so they can be looked at. Only read with BATON_PREVIEW=1.
enum PreviewOptions {
    private static var wanted: String? {
        let environment = ProcessInfo.processInfo.environment
        return environment["BATON_PREVIEW"] == "1" ? environment["BATON_PREVIEW_SHEET"] : nil
    }

    static var sheet: AccountSheet? {
        switch wanted {
        case "add": .add
        case "replace": .replace(.init(id: "g2", name: "Extra Gmail 2", kind: .token))
        case "rename": .rename(.init(id: "g1", name: "Extra Gmail 1", kind: .token))
        default: nil
        }
    }

    static var opensSettings: Bool { wanted == "settings" || wanted == "auto" || wanted == "uninstall" }
    static var confirmsAuto: Bool { wanted == "auto" }
    static var confirmsUninstall: Bool { wanted == "uninstall" }
}
