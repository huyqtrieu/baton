import BatonKit
import Foundation
import Testing

@testable import Baton

private func date(_ text: String) -> Date { try! Date(text + "+07:00", strategy: .iso8601) }

struct LevelTests {
    @Test(arguments: [(100, Level.good), (41, .good), (40, .medium), (11, .medium), (10, .low), (0, .low)])
    func followsTheWarning(left: Int, level: Level) { #expect(Level(left: left, warning: 10) == level) }

    @Test func aHighWarningWinsOverOrange() { #expect(Level(left: 45, warning: 50) == .low) }
}

struct TimeTextTests {
    let text = TimeText(timeZone: TimeZone(identifier: "Asia/Ho_Chi_Minh")!)
    let now = date("2026-12-28T10:00:00")

    @Test func resets() {
        #expect(text.reset(date("2026-12-28T15:40:00"), now: now) == "resets at 15:40")
        #expect(text.reset(date("2026-12-29T02:05:00"), now: now) == "resets tomorrow at 02:05")
        #expect(text.reset(date("2026-12-31T09:00:00"), now: now) == "resets Thursday at 09:00")
        #expect(text.reset(date("2027-01-03T09:00:00"), now: now) == "resets Sunday at 09:00")
        #expect(text.reset(date("2027-01-20T09:00:00"), now: now) == "resets Jan 20 at 09:00")
    }

    @Test func ages() {
        #expect(text.ago(date("2026-12-28T09:59:40"), now: now) == "just now")
        #expect(text.ago(date("2026-12-28T10:00:05"), now: now) == "just now")
        #expect(text.ago(date("2026-12-28T09:55:00"), now: now) == "5 minutes ago")
        #expect(text.ago(date("2026-12-28T07:00:00"), now: now) == "3 hours ago")
        #expect(text.ago(date("2026-12-25T07:00:00"), now: now) == "3 days ago")
    }

    @Test func oneIsSingular() {
        #expect([0, 1, 2].map { TimeText.count($0, "minute") } == ["0 minutes", "1 minute", "2 minutes"])
        #expect(text.ago(date("2026-12-28T09:59:00"), now: now) == "1 minute ago")
        #expect(text.ago(date("2026-12-28T09:00:00"), now: now) == "1 hour ago")
        #expect(AccountText.life(Account(id: "a", name: "A", kind: .token, daysLeft: 1))?.text == "Token has 1 day left, create a new one soon")
    }

    @Test func days() {
        #expect(text.day(date("2026-12-28T00:10:00"), now: now) == "Today")
        #expect(text.day(date("2026-12-27T23:50:00"), now: now) == "Yesterday")
        #expect(text.day(date("2026-12-20T08:00:00"), now: now) == "Dec 20, 2026")
        #expect(text.clock(date("2026-12-28T08:05:00")) == "08:05")
    }
}

struct QuotaTests {
    let now = Date(timeIntervalSince1970: 1000)

    @Test func dropsWindowsThatHaveReset() {
        let quota = Quota(fiveHour: Window(left: 8, resetsAt: 1000), sevenDay: Window(left: 41, resetsAt: 1001), updatedMs: 0)
        #expect(quota.live(at: now)?.fiveHour == nil)
        #expect(quota.live(at: now)?.sevenDay?.left == 41)
        #expect(quota.live(at: now.addingTimeInterval(1)) == nil)
    }

    @Test func spokenForm() {
        let quota = Quota(fiveHour: Window(left: 8, resetsAt: 2000), sevenDay: nil, updatedMs: 0)
        #expect(AccountText.spoken(quota) == "8% left in the 5-hour window, no data yet for the 7-day window")
        #expect(AccountText.spoken(nil) == "No quota yet")
    }

    @Test func warnsAboutEitherWindow() {
        let quota = Quota(fiveHour: Window(left: 60, resetsAt: 2000), sevenDay: Window(left: 9, resetsAt: 3000), updatedMs: 0)
        #expect(quota.lowWindows(warning: 10).map(\.name) == ["7-day window"])
        #expect(quota.lowWindows(warning: 5).isEmpty)
    }
}

struct AccountTextTests {
    func token(_ days: Int?) -> Account { Account(id: "a", name: "A", kind: .token, tail: "7Qx", daysLeft: days) }

    @Test func kinds() {
        #expect(AccountText.kind(token(1)) == "Long-lived token …7Qx")
        #expect(AccountText.kind(Account(id: "k", name: "K", kind: .apiKey, tail: "9fK")) == "API key …9fK, pay per use")
        #expect(AccountText.kind(Account(id: "main", name: "M", kind: .login)) == "Signed in to Claude Code")
    }

    @Test func tokenLife() {
        #expect(AccountText.life(token(nil)) == nil)
        #expect(AccountText.life(token(31)) == .init(text: "Token has 31 days left", level: .good))
        #expect(AccountText.life(token(30)) == .init(text: "Token has 30 days left, create a new one soon", level: .medium))
        #expect(AccountText.life(token(0)) == .init(text: "Token has expired, replace it", level: .low))
        #expect(AccountText.life(token(-3))?.level == .low)
    }

    @Test func menuBar() {
        let now = Date(timeIntervalSince1970: 1000)
        var status = Status(active: "a", accounts: [token(90)])
        #expect(AccountText.menuTitle(status, now: now) == "")
        status.accounts[0].quota = Quota(fiveHour: Window(left: 8, resetsAt: 2000), sevenDay: nil, updatedMs: 0)
        #expect(AccountText.menuTitle(status, now: now) == "8%")
        #expect(AccountText.menuTitle(status, now: Date(timeIntervalSince1970: 2000)) == "")
        status.accounts = [Account(id: "a", name: "K", kind: .apiKey)]
        #expect(AccountText.menuTitle(status, now: now) == "API")
        #expect(AccountText.menuTitle(nil, now: now) == "")
    }

    @Test func limitsOnWhatCanBeDone() {
        let status = Status(active: "a", accounts: [Account(id: "main", name: "M", kind: .login), token(90), Account(id: "b", name: "B", kind: .token)])
        #expect(!status.accounts[0].hasSecret)
        #expect(status.removalBlock(status.accounts[0]) != nil)
        #expect(status.removalBlock(status.accounts[1]) == "In use, choose another account before you delete it")
        #expect(status.removalBlock(status.accounts[2]) == nil)
    }
}

struct EventTextTests {
    let status = Status(active: "a", accounts: [Account(id: "main", name: "Main account", kind: .login), Account(id: "a", name: "Client A", kind: .token)])

    @Test func choices() {
        let line = EventText(Event(atMs: 0, kind: "use", from: "main", to: "a", cause: "user"), in: status)
        #expect(line.title == "Chose Client A")
        #expect(line.detail == "Chosen by you, before that Main account")
    }

    @Test func automaticSwitch() {
        let line = EventText(Event(atMs: 0, kind: "switch", from: "a", to: "gone", cause: "auto"), in: status)
        #expect(line.title == "Switched to Deleted account")
        #expect(line.detail == "Automatic, before that Client A")
    }

    @Test func errors() {
        let line = EventText(Event(atMs: 0, kind: "error", from: "a", result: "sign-in refused"), in: status)
        #expect(line.title == "Problem with Client A")
        #expect(line.detail == "sign-in refused")
    }

    @Test func newestFirst() {
        var status = status
        status.events = [Event(atMs: 1, kind: "use"), Event(atMs: 3, kind: "use"), Event(atMs: 2, kind: "use")]
        #expect(status.newestEvents.map(\.atMs) == [3, 2, 1])
    }

    @Test func theBatonFillsWithWhatIsLeft() {
        #expect([nil, 0, 1, 25, 26, 60, 94, 100].map(BatonGlyph.filled) == [0, 0, 1, 1, 2, 3, 4, 4])
    }

    @Test func aPanelRowSaysTheMostImportantThing() {
        let quota = Quota(fiveHour: nil, sevenDay: Window(left: 36, resetsAt: 2000), updatedMs: 0)
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token, daysLeft: 9), quota: quota) == "36% of 7 days")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token, error: "broken", daysLeft: -1), quota: quota) == "Token expired")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .apiKey, error: "broken"), quota: nil) == "Problem")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .apiKey), quota: nil) == "Pay per use")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token), quota: nil) == AccountText.noQuota)
    }
}
