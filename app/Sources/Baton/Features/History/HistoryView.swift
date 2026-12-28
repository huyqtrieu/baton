import BatonKit
import SwiftUI

struct HistoryView: View {
    @Environment(AppStore.self) private var store
    var status: Status

    var body: some View {
        if status.events.isEmpty {
            ContentUnavailableView("Chưa có gì", systemImage: "clock", description: Text("Các lần đổi account sẽ hiện ở đây."))
        } else {
            Form {
                ForEach(days, id: \.title) { day in
                    Section(day.title) {
                        ForEach(Array(day.events.enumerated()), id: \.offset) { row($0.element) }
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var days: [(title: String, events: [Event])] {
        var result: [(title: String, events: [Event])] = []
        for event in status.newestEvents {
            let title = TimeText().day(event.date, now: store.now)
            if result.last?.title == title {
                result[result.count - 1].events.append(event)
            } else {
                result.append((title, [event]))
            }
        }
        return result
    }

    private func row(_ event: Event) -> some View {
        let text = EventText(event, in: status)
        return HStack(spacing: 14) {
            Image(systemName: text.symbol)
                .font(.title3)
                .foregroundStyle(event.kind == "error" ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(text.title).fontWeight(.semibold)
                if !text.detail.isEmpty { Text(text.detail).font(.callout).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 12)
            Text(TimeText().clock(event.date)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private extension Event {
    var date: Date { Date(timeIntervalSince1970: TimeInterval(atMs) / 1000) }
}
