import Foundation
import Testing

@testable import BatonKit

private let token = "sk-ant-oat01-CANARY7Qx"
private let key = "sk-ant-api03-CANARY9fK"

private func refused(_ body: () async throws -> Void) async -> Bool {
    do {
        try await body()
        return false
    } catch { return error is CoreError && !error.localizedDescription.contains("CANARY") }
}

@Test func sampleMatchesTheFixture() throws {
    let url = try #require(Bundle.module.url(forResource: "status", withExtension: "json", subdirectory: "Fixtures"))
    #expect(try JSONDecoder().decode(Status.self, from: Data(contentsOf: url)) == .sample)
}

@Test func mockUsesAnAccountAndRecordsIt() async throws {
    let core = MockCore()
    try await core.use("main")
    let status = try await core.status()
    #expect(status.active == "main")
    #expect(status.events.first?.from == "a1")
    #expect(status.events.first?.to == "main")
    #expect(await refused { try await core.use("nope") })
}

@Test func mockAddsAccounts() async throws {
    let core = MockCore(Status(active: "main", accounts: [Account(id: "main", name: "Account chính", kind: .login)]))
    try await core.add(name: " Client B ", kind: .token, secret: token, created: Date(timeIntervalSinceNow: -10.5 * 86400))
    try await core.add(name: "Key", kind: .apiKey, secret: key, created: nil)
    let status = try await core.status()
    #expect(status.accounts.map(\.name) == ["Account chính", "Client B", "Key"])
    #expect(status.accounts.map(\.tail) == ["", "7Qx", "9fK"])
    #expect(status.accounts.map(\.daysLeft) == [nil, 355, nil])
    #expect(status.backupKey == status.accounts[2].id)
    #expect(Set(status.accounts.map(\.id)).count == 3)
}

@Test func mockRefusesBadAccounts() async throws {
    let core = MockCore()
    #expect(await refused { try await core.add(name: "Client A", kind: .token, secret: token, created: nil) })
    #expect(await refused { try await core.add(name: "a1", kind: .token, secret: token, created: nil) })
    #expect(await refused { try await core.add(name: " ", kind: .token, secret: token, created: nil) })
    #expect(await refused { try await core.add(name: "B", kind: .token, secret: key, created: nil) })
    #expect(await refused { try await core.add(name: "B", kind: .apiKey, secret: token, created: nil) })
    #expect(await refused { try await core.add(name: "B", kind: .login, secret: token, created: nil) })
    #expect(try await core.status() == .sample)
}

@Test func mockReplacesASecret() async throws {
    let core = MockCore()
    try await core.replaceSecret(of: "a2", with: "sk-ant-oat01-CANARYnew")
    let account = try #require(try await core.status().accounts.first { $0.id == "a2" })
    #expect(account.tail == "new")
    #expect(account.error.isEmpty)
    #expect(account.daysLeft == 365)
    #expect(await refused { try await core.replaceSecret(of: "a2", with: key) })
    #expect(await refused { try await core.replaceSecret(of: "main", with: token) })
}

@Test func mockRenames() async throws {
    let core = MockCore()
    try await core.rename("a1", to: "Client B")
    try await core.rename("a1", to: "Client B")
    #expect(try await core.status().accounts[1].name == "Client B")
    #expect(await refused { try await core.rename("a1", to: "API") })
}

@Test func mockRemoves() async throws {
    let core = MockCore()
    #expect(await refused { try await core.remove("main") })
    #expect(await refused { try await core.remove("a1") })
    try await core.setAuto(on: true, left: nil)
    try await core.remove("a3")
    let status = try await core.status()
    #expect(status.accounts.map(\.id) == ["main", "a1", "a2"])
    #expect(status.backupKey.isEmpty)
    #expect(!status.autoSwitch)
    #expect(await refused { try await core.setAuto(on: true, left: nil) })
}

@Test func anotherKeyTakesThePlaceOfARemovedBackup() async throws {
    let core = MockCore()
    try await core.add(name: "API 2", kind: .apiKey, secret: key, created: nil)
    try await core.remove("a3")
    let status = try await core.status()
    #expect(status.backupKey == status.accounts.last?.id)
    #expect(!status.autoSwitch)
}

@Test func mockKeepsTheLimitsInOrder() async throws {
    let core = MockCore()
    #expect(await refused { try await core.setWarning(left: 0) })
    #expect(await refused { try await core.setWarning(left: 51) })
    #expect(await refused { try await core.setAuto(on: true, left: 11) })
    try await core.setAuto(on: true, left: 8)
    try await core.setWarning(left: 6)
    let status = try await core.status()
    #expect(status.thresholdLeft == 6)
    #expect(status.autoLeft == 6)
    #expect(status.autoSwitch)
}

@Test func mockEmitsAtTheStartAndOnEveryChange() async throws {
    let core = MockCore()
    var changes = core.changes().makeAsyncIterator()
    #expect(await changes.next() != nil)
    try await core.use("main")
    #expect(await changes.next() != nil)
}
