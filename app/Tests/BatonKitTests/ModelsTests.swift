import Foundation
import Testing

@testable import BatonKit

@Test func decodesStatus() throws {
    let url = try #require(Bundle.module.url(forResource: "status", withExtension: "json", subdirectory: "Fixtures"))
    let status = try JSONDecoder().decode(Status.self, from: Data(contentsOf: url))
    #expect(status.accounts.map(\.kind) == [.login, .token, .token, .apiKey])
    #expect(status.accounts[1].quota?.fiveHour?.left == 8)
    #expect(status.accounts[1].quota?.sevenDay == nil)
    #expect(status.accounts[2].daysLeft == -3)
    #expect(status.accounts[3].quota == nil)
    #expect(status.sessions[0].busy)
    #expect(status.pausedClaude == nil)
    #expect(status.mcp == Status.sample.mcp)
}

@Test func readsWhatKeepsAutomaticUsePaused() throws {
    let text = #"{"version":1,"active":"main","backup_key":"","threshold_left":10,"auto_left":5,"auto_switch":true,"refresh_min":5,"paused_claude":"9.9.9","accounts":[],"sessions":[],"logins":[],"mcp":{"connectors":false,"profiles":[],"projects":[],"everywhere":[]},"shell":"on","claude_command":"/c","events":[],"state_dir":"/s"}"#
    #expect(try JSONDecoder().decode(Status.self, from: Data(text.utf8)).pausedClaude == "9.9.9")
}
