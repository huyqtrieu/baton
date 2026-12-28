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
        #expect(text.reset(date("2026-12-28T15:40:00"), now: now) == "reset lúc 15:40")
        #expect(text.reset(date("2026-12-29T02:05:00"), now: now) == "reset 02:05 ngày mai")
        #expect(text.reset(date("2026-12-31T09:00:00"), now: now) == "reset 09:00 thứ Năm")
        #expect(text.reset(date("2027-01-03T09:00:00"), now: now) == "reset 09:00 Chủ Nhật")
        #expect(text.reset(date("2027-01-20T09:00:00"), now: now) == "reset 09:00 ngày 20/1")
    }

    @Test func ages() {
        #expect(text.ago(date("2026-12-28T09:59:40"), now: now) == "vừa xong")
        #expect(text.ago(date("2026-12-28T10:00:05"), now: now) == "vừa xong")
        #expect(text.ago(date("2026-12-28T09:55:00"), now: now) == "5 phút trước")
        #expect(text.ago(date("2026-12-28T07:00:00"), now: now) == "3 giờ trước")
        #expect(text.ago(date("2026-12-25T07:00:00"), now: now) == "3 ngày trước")
    }

    @Test func days() {
        #expect(text.day(date("2026-12-28T00:10:00"), now: now) == "Hôm nay")
        #expect(text.day(date("2026-12-27T23:50:00"), now: now) == "Hôm qua")
        #expect(text.day(date("2026-12-20T08:00:00"), now: now) == "Ngày 20/12/2026")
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
        #expect(AccountText.spoken(quota) == "Còn 8% trong 5 giờ, 7 ngày chưa có số liệu")
        #expect(AccountText.spoken(nil) == "Chưa có số liệu")
    }

    @Test func warnsAboutEitherWindow() {
        let quota = Quota(fiveHour: Window(left: 60, resetsAt: 2000), sevenDay: Window(left: 9, resetsAt: 3000), updatedMs: 0)
        #expect(quota.lowWindows(warning: 10).map(\.name) == ["7 ngày"])
        #expect(quota.lowWindows(warning: 5).isEmpty)
    }
}

struct AccountTextTests {
    func token(_ days: Int?) -> Account { Account(id: "a", name: "A", kind: .token, tail: "7Qx", daysLeft: days) }

    @Test func kinds() {
        #expect(AccountText.kind(token(1)) == "Token dài hạn …7Qx")
        #expect(AccountText.kind(Account(id: "k", name: "K", kind: .apiKey, tail: "9fK")) == "API key …9fK, trả tiền theo lượng dùng")
        #expect(AccountText.kind(Account(id: "main", name: "M", kind: .login)) == "Đăng nhập trong Claude Code")
    }

    @Test func tokenLife() {
        #expect(AccountText.life(token(nil)) == nil)
        #expect(AccountText.life(token(31)) == .init(text: "Token còn 31 ngày", level: .good))
        #expect(AccountText.life(token(30)) == .init(text: "Token còn 30 ngày, nên tạo lại", level: .medium))
        #expect(AccountText.life(token(0)) == .init(text: "Token đã hết hạn, hãy thay token", level: .low))
        #expect(AccountText.life(token(-3))?.level == .low)
    }

    @Test func menuBar() {
        let now = Date(timeIntervalSince1970: 1000)
        var status = Status(active: "a", accounts: [token(90)])
        #expect(AccountText.menuTitle(status, now: now) == "--")
        status.accounts[0].quota = Quota(fiveHour: Window(left: 8, resetsAt: 2000), sevenDay: nil, updatedMs: 0)
        #expect(AccountText.menuTitle(status, now: now) == "8%")
        #expect(AccountText.menuTitle(status, now: Date(timeIntervalSince1970: 2000)) == "--")
        status.accounts = [Account(id: "a", name: "K", kind: .apiKey)]
        #expect(AccountText.menuTitle(status, now: now) == "API")
        #expect(AccountText.menuTitle(nil, now: now) == "--")
    }

    @Test func limitsOnWhatCanBeDone() {
        let status = Status(active: "a", accounts: [Account(id: "main", name: "M", kind: .login), token(90), Account(id: "b", name: "B", kind: .token)])
        #expect(!status.accounts[0].hasSecret)
        #expect(status.removalBlock(status.accounts[0]) != nil)
        #expect(status.removalBlock(status.accounts[1]) == "Đang dùng, hãy chọn account khác trước khi xóa")
        #expect(status.removalBlock(status.accounts[2]) == nil)
    }
}

struct EventTextTests {
    let status = Status(active: "a", accounts: [Account(id: "main", name: "Account chính", kind: .login), Account(id: "a", name: "Client A", kind: .token)])

    @Test func choices() {
        let line = EventText(Event(atMs: 0, kind: "use", from: "main", to: "a", cause: "user"), in: status)
        #expect(line.title == "Chọn Client A")
        #expect(line.detail == "Bạn chọn, trước đó là Account chính")
    }

    @Test func automaticSwitch() {
        let line = EventText(Event(atMs: 0, kind: "switch", from: "a", to: "gone", cause: "auto"), in: status)
        #expect(line.title == "Chuyển sang Account đã xóa")
        #expect(line.detail == "Tự động, trước đó là Client A")
    }

    @Test func errors() {
        let line = EventText(Event(atMs: 0, kind: "error", from: "a", result: "đăng nhập bị từ chối"), in: status)
        #expect(line.title == "Lỗi với Client A")
        #expect(line.detail == "đăng nhập bị từ chối")
    }

    @Test func newestFirst() {
        var status = status
        status.events = [Event(atMs: 1, kind: "use"), Event(atMs: 3, kind: "use"), Event(atMs: 2, kind: "use")]
        #expect(status.newestEvents.map(\.atMs) == [3, 2, 1])
    }

    @Test func theNeedleStandsNearTheNumber() {
        let symbols = [94, 60, 8].map { left in
            let quota = Quota(fiveHour: Window(left: left, resetsAt: 2000), sevenDay: nil, updatedMs: 0)
            return AccountText.menuSymbol(Status(active: "a", accounts: [Account(id: "a", name: "A", kind: .login, quota: quota)]), now: Date(timeIntervalSince1970: 1000))
        }
        #expect(symbols == [100, 67, 0].map { "gauge.with.dots.needle.\($0)percent" })
    }

    @Test func aPanelRowSaysTheMostImportantThing() {
        let quota = Quota(fiveHour: nil, sevenDay: Window(left: 36, resetsAt: 2000), updatedMs: 0)
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token, daysLeft: 9), quota: quota) == "36% trong 7 ngày")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token, error: "hỏng", daysLeft: -1), quota: quota) == "Token hết hạn")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .apiKey, error: "hỏng"), quota: nil) == "Có lỗi")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .apiKey), quota: nil) == "Trả tiền")
        #expect(AccountText.brief(Account(id: "a", name: "A", kind: .token), quota: nil) == AccountText.noQuota)
    }
}
