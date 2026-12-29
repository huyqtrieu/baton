import BatonKit
import Foundation

/// The only forms in which a secret may appear on screen.
enum SecretText {
    private static let dots = "••••••••"
    private static let tokenPrefix = "sk-ant-oat", keyPrefix = "sk-ant-api"

    private static func clean(_ secret: String) -> String { secret.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The public prefix and the last 3 characters; nothing at all of a text that is not a Claude secret.
    static func masked(_ secret: String) -> String {
        let text = clean(secret)
        if text.isEmpty { return "" }
        guard text.hasPrefix(tokenPrefix) || text.hasPrefix(keyPrefix),
            let dash = text.dropFirst(tokenPrefix.count).firstIndex(of: "-"),
            text.distance(from: dash, to: text.endIndex) > 12
        else { return dots }
        return text[...dash] + dots + text.suffix(3)
    }

    /// Why the pasted text can not be right, before it is sent anywhere.
    static func problem(_ secret: String, kind: AccountKind) -> String? {
        let text = clean(secret)
        if text.isEmpty { return nil }
        if kind == .apiKey {
            if text.hasPrefix(keyPrefix) { return nil }
            return text.hasPrefix(tokenPrefix) ? "This is a long-lived token. Choose the type Long-lived token." : "An API key must start with \(keyPrefix)."
        }
        if text.hasPrefix(tokenPrefix) { return nil }
        return text.hasPrefix(keyPrefix) ? "This is an API key. Choose the type API key." : "A token must start with \(tokenPrefix)."
    }
}
