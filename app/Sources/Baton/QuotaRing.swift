import BatonKit
import SwiftUI

/// What is left: outer ring 5 hours, inner ring 7 days. A dashed track means there is no number.
struct QuotaRing: View {
    var quota: Quota
    var warning: Int
    var size: CGFloat

    private var line: CGFloat { (size * 0.105).rounded(.up) }

    var body: some View {
        ZStack {
            Arc(window: quota.fiveHour, warning: warning, line: line)
            Arc(window: quota.sevenDay, warning: warning, line: line)
                .padding(line + max(2, line * 0.25))
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AccountText.spoken(quota))
        .accessibilityAddTraits(.isImage)
    }
}

private struct Arc: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var window: QuotaWindow?
    var warning: Int
    var line: CGFloat

    var body: some View {
        if let window {
            let level = Level(left: window.left, warning: warning)
            ZStack {
                Circle().stroke(.quaternary, lineWidth: line)
                Circle()
                    .trim(from: 0, to: CGFloat(window.left) / 100)
                    .stroke(level.color, style: StrokeStyle(lineWidth: line, lineCap: window.left > 0 ? .round : .butt))
                    .rotationEffect(.degrees(-90))
            }
            .animation(reduceMotion ? nil : .smooth, value: window.left)
        } else {
            Circle().stroke(.quaternary, style: StrokeStyle(lineWidth: max(1, line / 4), dash: [line / 2, line / 2]))
        }
    }
}

/// The ring, or a symbol when there is no quota to draw.
struct AccountMark: View {
    var account: Account
    var quota: Quota?
    var warning: Int
    var size: CGFloat

    var body: some View {
        if let quota {
            QuotaRing(quota: quota, warning: warning, size: size)
        } else {
            Image(systemName: account.kind == .apiKey ? "key.fill" : "person.fill")
                .font(.system(size: size * 0.4))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .background(.quaternary.opacity(0.6), in: .circle)
                .accessibilityHidden(true)
        }
    }
}
