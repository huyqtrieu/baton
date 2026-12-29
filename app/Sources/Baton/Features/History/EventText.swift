import BatonKit

struct EventText {
    var title: String
    var detail: String
    var symbol: String

    init(_ event: Event, in status: Status) {
        var details: [String] = []
        switch event.cause {
        case "user": details.append("Chosen by you")
        case "auto": details.append("Automatic")
        default: break
        }
        switch event.kind {
        case "error":
            let id = event.to.isEmpty ? event.from : event.to
            title = id.isEmpty ? "Problem" : "Problem with \(status.accountName(id))"
            symbol = "exclamationmark.triangle"
        case "login":
            title = "The sign-in in Claude Code has changed"
            symbol = "person.2"
        case "use", "switch":
            title = "\(event.kind == "use" ? "Chose" : "Switched to") \(status.accountName(event.to))"
            symbol = event.kind == "use" ? "person.crop.circle.badge.checkmark" : "arrow.left.arrow.right"
            if !event.from.isEmpty && event.from != event.to { details.append("before that \(status.accountName(event.from))") }
        default:
            title = "Other change"
            symbol = "clock"
        }
        if !event.result.isEmpty { details.append(event.result) }
        detail = details.joined(separator: ", ")
    }
}
