import BatonKit
import Foundation
import Testing

@testable import Baton

struct AccountFormTests {
    @Test func takingTheSecretClearsIt() {
        var form = AccountForm(name: " A ", secret: " sk-ant-oat01-CANARY\n")
        #expect(form.canAdd)
        #expect(form.takeSecret() == "sk-ant-oat01-CANARY")
        #expect(form.secret.isEmpty)
        #expect(!form.canAdd)
        #expect(form.cleanName == "A")
    }

    @Test func needsNameAndSecret() {
        #expect(!AccountForm(name: "A", secret: " ").canAdd)
        #expect(!AccountForm(name: " ", secret: "sk-ant-oat01-CANARY").canAdd)
    }

    @Test func onlyTokensHaveACreationDate() {
        var form = AccountForm()
        #expect(form.creationDate == nil)
        form.knowsCreated = true
        #expect(form.creationDate == form.created)
        form.kind = .apiKey
        #expect(form.creationDate == nil)
    }
}

struct PreviewCoreTests {
    @Test func behavesLikeACoreAndKeepsOnlyTheTail() async throws {
        let core = PreviewCore(delay: .zero)
        try await core.add(name: "Mới", kind: .apiKey, secret: "sk-sk-ant-oat01-CANARY-xyz", created: nil)
        let status = try await core.status()
        #expect(status.accounts.last?.tail == "xyz")
        #expect(!String(describing: status).contains("CANARY"))
        await #expect(throws: CoreError.self) { try await core.remove("main") }
        await #expect(throws: CoreError.self) { try await core.replaceSecret(of: "main", with: "CANARY") }
        await #expect(throws: CoreError.self) { try await core.remove(status.active) }
    }
}
