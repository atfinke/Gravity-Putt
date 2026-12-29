// Compose landscape store artwork from unmodified simulator captures.
// Run with xcrun swift StoreArtwork.swift <capture folder> <output folder>.
import AppKit
import ImageIO

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 3 else { fail("Usage: xcrun swift StoreArtwork.swift <capture folder> <output folder>") }
let input = URL(fileURLWithPath: args[1], isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
let output = URL(fileURLWithPath: args[2], isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
guard input != output else { fail("Keep the original captures separate from the store artwork.") }
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

func ink(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

struct Card {
    let key: String
    let title: String
    let accent: String
    let light: Int
    let tint: Int
}

let cards = [
    Card(key: "01-curve", title: "Bend it with ", accent: "gravity", light: 0xBCAEFD, tint: 0x7252FA),
    Card(key: "02-aim", title: "Pull back to ", accent: "aim", light: 0x82D4FF, tint: 0x208BFF),
    Card(key: "03-landing", title: "Putt from a ", accent: "planet", light: 0xFFC477, tint: 0xFA8D30),
]

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func gradient(_ colors: [NSColor]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: colors.map { $0.cgColor } as CFArray, locations: nil)!
}

func backdrop(_ ctx: CGContext, width: CGFloat, card: Card) {
    let height: CGFloat = 1000
    let center = CGPoint(x: width * 0.55, y: 190)
    ctx.drawRadialGradient(
        gradient([ink(card.tint, 0.62), ink(card.tint, 0)]),
        startCenter: center, startRadius: 0, endCenter: center,
        endRadius: width * 0.65, options: [])
    var seed: UInt64 = 213
    func next() -> CGFloat {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1
        return CGFloat(seed >> 40) / 16_777_216
    }
    for _ in 0..<520 {
        let x = next() * width
        let y = next() * height
        let r = 0.5 + next() * 1.9
        ctx.setFillColor(ink(0xEEE7FF, 0.16 + next() * 0.6).cgColor)
        ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }
    for (x, y, radius) in [
        (CGFloat(-200), CGFloat(100), CGFloat(540)),
        (width + 170, 720, 375),
    ] {
        let point = CGPoint(x: x, y: y)
        ctx.drawRadialGradient(
            gradient([ink(card.tint, 0.56), ink(card.tint, 0)]),
            startCenter: point, startRadius: radius,
            endCenter: point, endRadius: radius + 195, options: [])
        let disk = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        ctx.saveGState()
        ctx.addEllipse(in: disk)
        ctx.clip()
        ctx.drawLinearGradient(
            gradient([ink(card.light), ink(card.tint), ink(0x240F51)]),
            start: CGPoint(x: x - radius / 2, y: y + radius),
            end: CGPoint(x: x + radius / 2, y: y - radius),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.setStrokeColor(ink(0xFFFFFF, 0.17).cgColor)
        for delta in [CGFloat(0.48), 0.60, 0.80] {
            ctx.setLineWidth(delta == 0.48 ? 72 : 16)
            ctx.strokeEllipse(
                in: CGRect(
                    x: x - radius * 1.45, y: y - radius * delta,
                    width: radius * 2.2, height: radius * 2.6))
        }
        ctx.restoreGState()
        ctx.setStrokeColor(ink(0xFFFFFF, 0.88).cgColor)
        ctx.setLineWidth(12)
        ctx.strokeEllipse(in: disk)
    }
}

func device(_ ctx: CGContext, image: CGImage, screen: CGRect, isPad: Bool) {
    let bezel: CGFloat = isPad ? 27 : 20
    let curve: CGFloat = isPad ? 19 : 94
    let shell = screen.insetBy(dx: -bezel, dy: -bezel)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -15), blur: 34, color: ink(0, 0.65).cgColor)
    ctx.setFillColor(ink(0x060609).cgColor)
    ctx.addPath(rounded(shell, curve + bezel))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(rounded(shell, curve + bezel))
    ctx.clip()
    let metal = gradient([ink(0xC0BFCB), ink(0x545058), ink(0x0A0A0D), ink(0x777781), ink(0xCBCACC)])
    ctx.drawLinearGradient(
        metal, start: shell.origin, end: CGPoint(x: shell.maxX, y: shell.maxY), options: [])
    ctx.setFillColor(ink(0x030306).cgColor)
    ctx.addPath(rounded(shell.insetBy(dx: 5, dy: 5), curve + bezel - 5))
    ctx.fillPath()
    ctx.addPath(rounded(screen, curve))
    ctx.clip()
    ctx.draw(image, in: screen)
    if !isPad {
        ctx.setFillColor(ink(0).cgColor)
        ctx.addPath(rounded(CGRect(x: screen.minX + 18, y: screen.midY - 91, width: 54, height: 182), 27))
        ctx.fillPath()
    }
    ctx.restoreGState()
}

func headline(_ title: String, accent: String, tint: Int, center: CGPoint, size: CGFloat) {
    let system = NSFont.systemFont(ofSize: size, weight: .heavy)
    let font =
        system.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? system
    let line = NSMutableAttributedString(
        string: title + accent,
        attributes: [
            .font: font, .foregroundColor: NSColor.white, .kern: -size * 0.024,
        ])
    line.addAttribute(
        .foregroundColor, value: ink(tint),
        range: NSRange(location: title.utf16.count, length: accent.utf16.count))
    line.draw(at: CGPoint(x: center.x - line.size().width / 2, y: center.y - line.size().height / 2))
}

func render(_ source: URL, card: Card, size: (Int, Int)) {
    guard let png = CGImageSourceCreateWithURL(source as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(png, 0, nil),
        (image.width, image.height) == size
    else {
        fail("Expected a \(size.0) × \(size.1) landscape capture at \(source.path)")
    }
    let pad = image.width * 2 < image.height * 3
    let ctx = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let unit = CGFloat(image.height) / 1000
    let width = CGFloat(image.width) / unit
    let canvas = CGRect(x: 0, y: 0, width: width, height: 1000)
    ctx.scaleBy(x: unit, y: unit)
    ctx.setFillColor(ink(0x0E061A).cgColor)
    ctx.fill(canvas)
    ctx.interpolationQuality = .high
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    backdrop(ctx, width: width, card: card)
    let scale: CGFloat = pad ? 0.740 : 0.752
    let screen = CGRect(x: width * (1 - scale) / 2, y: 56, width: width * scale, height: 1000 * scale)
    device(ctx, image: image, screen: screen, isPad: pad)
    headline(
        card.title, accent: card.accent, tint: card.light, center: CGPoint(x: width / 2, y: 915),
        size: pad ? 94 : 106)
    NSGraphicsContext.restoreGraphicsState()
    let url = output.appendingPathComponent(source.lastPathComponent)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil),
        let composite = ctx.makeImage()
    else { fail("Could not create \(url.path)") }
    CGImageDestinationAddImage(dest, composite, nil)
    guard CGImageDestinationFinalize(dest) else { fail("Could not write \(url.path)") }
    print(url.lastPathComponent)
}

// Match the landscape devices in Snapfile. Keep the first-hole capture for QA.
let devices = [("iPhone 17 Pro Max", (2868, 1320)), ("iPad Pro 13-inch (M5)", (2752, 2064))]
let sources = devices.flatMap { device, size in
    cards.map { card in (input.appendingPathComponent("\(device)-\(card.key).png"), card, size) }
}
for (url, _, _) in sources where !FileManager.default.fileExists(atPath: url.path) {
    fail("Missing capture at \(url.path)")
}
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (url, card, size) in sources {
    autoreleasepool { render(url, card: card, size: size) }
}
