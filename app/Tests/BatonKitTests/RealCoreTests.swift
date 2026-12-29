import Foundation
import Testing

@testable import BatonKit

/// Runs against the real core in a temporary home: BATON_BINARY=/path/to/bin/baton swift test.
@Test(.enabled(if: ProcessInfo.processInfo.environment["BATON_BINARY"] != nil))
func drivesTheRealCore() async throws {
    let inherited = ProcessInfo.processInfo.environment
    let binary = try #require(inherited["BATON_BINARY"])
    let tools = try #require(inherited["BATON_FAKE_TOOLS"])
    let home = FileManager.default.temporaryDirectory.appending(path: "baton-real-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }
    let core = BatonCLI(
        executable: URL(filePath: binary),
        environment: ["HOME": home.path, "PATH": "\(tools):/usr/bin:/bin", "BATON_FAKE_DIR": home.path])

    try await core.add(name: "-Client A", kind: .token, secret: "sk-ant-oat01-CANARYabc7Qx", created: Date())
    try await core.add(name: "API", kind: .apiKey, secret: "sk-ant-api03-CANARYabc9fK", created: nil)
    var status = try await core.status()
    #expect(status.accounts.map(\.name) == ["Main account", "-Client A", "API"])
    #expect(status.accounts[1].daysLeft == 365)
    let id = status.accounts[1].id
    #expect(status.backupKey == status.accounts[2].id)

    try await core.rename(id, to: "Client B")
    try await core.replaceSecret(of: id, with: "sk-ant-oat01-CANARYnew123")
    try await core.use(id)
    try await core.setWarning(left: 20)
    try await core.setRefresh(minutes: 15)
    #expect(try await core.status().refreshMin == 15)
    status = try await core.status()
    #expect(status.active == id)
    #expect(status.accounts[1].name == "Client B")
    #expect(status.accounts[1].tail == "123")
    #expect(status.thresholdLeft == 20)
    #expect(status.events.first?.to == id)

    await #expect(throws: CoreError("This account is in use. Choose another one first: baton use NAME")) { try await core.remove(id) }
    await #expect(throws: CoreError("Open Claude with API once first: baton use API && baton run")) { try await core.setAuto(on: true, left: 5) }
    try await core.setAuto(on: false, left: nil)
    try await core.stopFallback()
    try await core.acceptClaude("9.9.9")
    #expect(try await core.status().fallback == nil)
    try await core.changeMcp(.addProfile("-Client A"))
    let profile = try #require(try await core.status().mcp.profiles.first)
    #expect(profile.name == "-Client A")
    try await core.changeMcp(.addServer(profile: profile.id, service: "jira", name: "", url: "", account: ""))
    try await core.changeMcp(.addServer(profile: profile.id, service: "custom", name: "My tool", url: "https://t.io/mcp", account: ""))
    try await core.changeMcp(.signIn("jira-client-a"))
    try await core.changeMcp(.setProject(home.path, profile: profile.id))
    try await core.changeMcp(.connectors(true))
    var mcp = try await core.status().mcp
    #expect(mcp.profiles[0].servers.map(\.name) == ["jira-client-a", "my-tool-client-a"])
    #expect(mcp.profiles[0].servers.map(\.state) == ["ok", ""])
    #expect(mcp.projects.count == 1 && mcp.connectors)
    #expect(try await core.githubAccounts() == ["github.com/me"])
    try await core.changeMcp(.removeProfile(profile.id))
    mcp = try await core.status().mcp
    #expect(mcp.profiles.isEmpty && mcp.projects.isEmpty)
    try await core.use("main")
    try await core.remove(id)
    #expect(try await core.status().accounts.count == 2)
}
