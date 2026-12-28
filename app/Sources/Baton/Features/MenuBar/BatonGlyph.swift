import AppKit

/// The baton of the app icon in one color for the menu bar. Its bands show what is left of the quota.
enum BatonGlyph {
    static let bands = 4

    /// How many bands are full; none when there is no number.
    static func filled(left: Int?) -> Int {
        guard let left else { return 0 }
        return min(bands, max(0, (left * bands + 99) / 100))
    }

    @MainActor private static var drawn: [Int: NSImage] = [:]

    /// A template image, so macOS colors it for a light or a dark menu bar.
    @MainActor static func image(filled: Int) -> NSImage {
        if let image = drawn[filled] { return image }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.translateBy(x: rect.midX, y: rect.midY)
            context.rotate(by: .pi / 4)
            let length: CGFloat = 20, width: CGFloat = 6.4, gap: CGFloat = 1.3
            context.addPath(CGPath(roundedRect: CGRect(x: -length / 2, y: -width / 2, width: length, height: width), cornerWidth: 1.8, cornerHeight: 1.8, transform: nil))
            context.clip()
            let band = (length - gap * CGFloat(bands - 1)) / CGFloat(bands)
            for index in 0..<bands {
                context.setFillColor(NSColor.black.withAlphaComponent(index < filled ? 1 : 0.32).cgColor)
                context.fill(CGRect(x: -length / 2 + CGFloat(index) * (band + gap), y: -width / 2, width: band, height: width))
            }
            return true
        }
        image.isTemplate = true
        drawn[filled] = image
        return image
    }
}
