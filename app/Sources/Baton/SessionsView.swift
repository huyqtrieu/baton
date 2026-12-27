import BatonKit
import SwiftUI

struct SessionsView: View {
    @Environment(AppStore.self) private var store
    var status: Status

    var body: some View {
        if status.sessions.isEmpty {
            ContentUnavailableView {
                Label("Không có phiên nào", systemImage: "terminal")
            } description: {
                Text("Phiên mở bằng \(Text("baton run").monospaced()) sẽ hiện ở đây.")
            }
        } else {
            Form {
                Section {
                    ForEach(status.sessions) { row($0) }
                } footer: {
                    Text("Mỗi phiên giữ account từ lúc mở. Chỉ thấy phiên mở bằng \(Text("baton run").monospaced()).")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .formStyle(.grouped)
        }
    }

    private func row(_ session: Session) -> some View {
        HStack(spacing: 14) {
            Image(systemName: session.busy ? "ellipsis.bubble.fill" : "moon.zzz")
                .font(.title3)
                .foregroundStyle(session.busy ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(URL(filePath: session.cwd).lastPathComponent).fontWeight(.semibold)
                Text((session.cwd as NSString).abbreviatingWithTildeInPath)
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                Text(status.accountName(session.account))
                Text(state(session)).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func state(_ session: Session) -> String {
        if session.busy { return "Đang trả lời" }
        if session.idleSinceMs <= 0 { return "Đang rảnh" }
        let since = Date(timeIntervalSince1970: TimeInterval(session.idleSinceMs) / 1000)
        return "Rảnh từ \(TimeText().ago(since, now: store.now))"
    }
}
