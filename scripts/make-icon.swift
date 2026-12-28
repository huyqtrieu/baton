// Draws the app icon: a relay baton on running-track lanes, filled like a quota gauge.
// usage: swift scripts/make-icon.swift OUT.iconset   (then: iconutil -c icns OUT.iconset)
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

func draw(_ c: CGContext, small: Bool) {
    // Apple's macOS grid: an 824 point tile on a 1024 point canvas.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.3))
    c.addPath(shape)
    c.setFillColor(color(0x0B6B52))
    c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(shape)
    c.clip()
    c.drawLinearGradient(gradient([(0, color(0x23C08A)), (1, color(0x07503F))]), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // The bend of a track, seen from above.
    let lanes: [CGFloat] = small ? [470, 760] : [330, 480, 630, 780, 930]
    c.setStrokeColor(color(0xFFFFFF, small ? 0.3 : 0.24))
    c.setLineWidth(small ? 26 : 11)
    for r in lanes { c.strokeEllipse(in: CGRect(x: 924 - r, y: 100 - r, width: 2 * r, height: 2 * r)) }

    c.translateBy(x: 512, y: 512)
    c.rotate(by: .pi / 4)
    // A hollow tube with flat ends; its near end shows the opening.
    let length: CGFloat = small ? 760 : 740, width: CGFloat = small ? 190 : 138
    let depth = width * 0.2
    let body = CGRect(x: -length / 2, y: -width / 2, width: length, height: width)
    let mouth = CGRect(x: body.maxX - depth, y: body.minY, width: 2 * depth, height: width)
    let tube = CGMutablePath()
    tube.addRect(body)
    tube.addEllipse(in: CGRect(x: body.minX - depth, y: body.minY, width: 2 * depth, height: width))
    tube.addEllipse(in: mouth)
    let baton = tube.union(CGPath(rect: body, transform: nil))
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -26), blur: 40, color: color(0x01261C, 0.6))
    c.addPath(baton)
    c.setFillColor(color(0xFFFFFF))
    c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(baton)
    c.clip()
    let across = (CGPoint(x: 0, y: width / 2), CGPoint(x: 0, y: -width / 2))
    let white = gradient([(0, color(0xE9F1ED)), (0.28, color(0xFFFFFF)), (0.6, color(0xE6EEEA)), (1, color(0x9DB5AA))])
    let amber = gradient([(0, color(0xFFC02E)), (0.28, color(0xFFDD70)), (0.6, color(0xFFB51C)), (1, color(0xC97400))])
    // Five bands: the coloured ones are what is left of the quota.
    let bands = small ? 3 : 5, filled = small ? 2 : 3
    let step = (length + 2 * depth) / CGFloat(bands), gap: CGFloat = small ? 30 : 13
    for i in 0..<bands {
        // Band edges bend with the tube.
        let start = body.minX - depth + step * CGFloat(i), end = start + step - (i == bands - 1 ? 0 : gap)
        let band = CGMutablePath()
        band.move(to: CGPoint(x: start, y: body.maxY))
        band.addQuadCurve(to: CGPoint(x: start, y: body.minY), control: CGPoint(x: start + (i == 0 ? -2 * depth : 2 * depth), y: 0))
        band.addLine(to: CGPoint(x: end + (i == bands - 1 ? depth : 0), y: body.minY))
        band.addQuadCurve(to: CGPoint(x: end + (i == bands - 1 ? depth : 0), y: body.maxY), control: CGPoint(x: end + 2 * depth, y: 0))
        band.closeSubpath()
        c.saveGState()
        c.addPath(band)
        c.clip()
        c.drawLinearGradient(i < filled ? amber : white, start: across.0, end: across.1, options: [])
        c.restoreGState()
        if i < bands - 1 {
            let line = CGMutablePath()
            line.move(to: CGPoint(x: end + gap / 4, y: body.maxY + gap))
            line.addQuadCurve(to: CGPoint(x: end + gap / 4, y: body.minY - gap), control: CGPoint(x: end + gap / 2 + 2 * depth, y: 0))
            c.addPath(line)
            c.setStrokeColor(color(0x07503F))
            c.setLineWidth(gap * 1.6)
            c.strokePath()
        }
    }
    c.restoreGState()

    c.addEllipse(in: mouth)
    c.setFillColor(color(0xFFFFFF))
    c.fillPath()
    c.saveGState()
    c.addEllipse(in: mouth.insetBy(dx: small ? 9 : 6, dy: small ? 20 : 13))
    c.clip()
    c.drawLinearGradient(gradient([(0, color(0x022B21)), (1, color(0x2B7561))]), start: across.0, end: across.1, options: [])
    c.restoreGState()
    c.restoreGState()
}

let out = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw(c, small: pixels <= 64)
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: out.appending(path: name))
    }
}
