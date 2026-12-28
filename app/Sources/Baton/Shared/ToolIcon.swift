import AppKit
import SwiftUI

/// The icon of the tool's own app when it is on this Mac, otherwise a plain symbol.
struct ToolIcon: View {
    var tool: String
    var size: CGFloat

    var body: some View {
        Group {
            if let image = Self.installed(tool) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Image(systemName: Self.symbol(tool))
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.82, height: size * 0.82)
                    .background(Self.color(tool).gradient, in: .rect(cornerRadius: size * 0.19))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    static func symbol(_ tool: String) -> String {
        switch tool {
        case "claude": "asterisk"
        case "antigravity": "sparkles"
        case "codex": "chevron.left.forwardslash.chevron.right"
        default: "app"
        }
    }

    private static func color(_ tool: String) -> Color {
        switch tool {
        case "claude": .orange
        case "antigravity": .blue
        case "codex": Color(white: 0.35)
        default: .gray
        }
    }

    private static let apps = [
        "claude": ["com.anthropic.claudefordesktop"], "antigravity": ["com.google.antigravity"], "codex": ["com.openai.codex", "com.openai.chat"],
    ]
    @MainActor private static var found: [String: NSImage] = [:]

    @MainActor static func installed(_ tool: String) -> NSImage? {
        if let image = found[tool] { return image }
        let places = (apps[tool] ?? []).lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        guard let place = places.first else { return nil }
        let image = NSWorkspace.shared.icon(forFile: place.path(percentEncoded: false))
        found[tool] = image
        return image
    }

    /// A small copy for menus, which draw an image at its own size.
    @MainActor static func menuImage(_ tool: String) -> Image {
        guard let image = installed(tool)?.copy() as? NSImage else { return Image(systemName: symbol(tool)) }
        image.size = NSSize(width: 16, height: 16)
        return Image(nsImage: image)
    }
}
