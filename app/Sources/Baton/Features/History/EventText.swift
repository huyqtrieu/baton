import BatonKit

/// One line of the history.
struct EventText {
    var title: String
    var detail: String
    var symbol: String

    init(_ event: Event, in status: Status) {
        var details: [String] = []
        switch event.cause {
        case "user": details.append("Bạn chọn")
        case "auto": details.append("Tự động")
        default: break
        }
        switch event.kind {
        case "error":
            let id = event.to.isEmpty ? event.from : event.to
            title = id.isEmpty ? "Có lỗi" : "Lỗi với \(status.accountName(id))"
            symbol = "exclamationmark.triangle"
        case "login":
            title = "Đăng nhập trong Claude Code đã thay đổi"
            symbol = "person.2"
        case "use", "switch":
            title = "\(event.kind == "use" ? "Chọn" : "Chuyển sang") \(status.accountName(event.to))"
            symbol = event.kind == "use" ? "person.crop.circle.badge.checkmark" : "arrow.left.arrow.right"
            if !event.from.isEmpty && event.from != event.to { details.append("trước đó là \(status.accountName(event.from))") }
        default:
            title = "Thay đổi khác"
            symbol = "clock"
        }
        if !event.result.isEmpty { details.append(event.result) }
        detail = details.joined(separator: ", ")
    }
}
