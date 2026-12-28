import BatonKit
import Foundation

/// What the account sheets hold while they are open.
struct AccountForm {
    var name = ""
    var kind = AccountKind.token
    var secret = ""
    var knowsCreated = false
    var created = Date()

    var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var hasSecret: Bool { !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isSecretFit: Bool { hasSecret && SecretText.problem(secret, kind: kind) == nil }
    var canAdd: Bool { !cleanName.isEmpty && isSecretFit }
    var creationDate: Date? { kind == .token && knowsCreated ? created : nil }

    /// Hands the secret over once; the form no longer holds it afterwards.
    mutating func takeSecret() -> String {
        defer { secret = "" }
        return secret.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
