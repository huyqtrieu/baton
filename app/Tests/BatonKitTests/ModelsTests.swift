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
}
