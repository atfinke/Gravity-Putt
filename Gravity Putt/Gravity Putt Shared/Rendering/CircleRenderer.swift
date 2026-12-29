//
//  CircleRenderer.swift
//  Gravity Putt
//

import SpriteKit

/// Artwork is in game units. Give every platform the same pixel budget, even
/// when a 1x Mac window and a 3x iPhone display use the very same course.
enum CircleRenderer {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    static func texture(width: Int, height: Int, draw: (CGContext) -> Void) -> SKTexture {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(ctx)
        let texture = SKTexture(cgImage: ctx.makeImage()!)
        texture.filteringMode = .linear
        return texture
    }

    /// A unit disc centered on the origin, with positive Y pointing up.
    static func disc(pixels: Int, draw: (CGContext) -> Void) -> SKTexture {
        texture(width: pixels, height: pixels) { ctx in
            let half = CGFloat(pixels) * 0.5
            ctx.translateBy(x: half, y: half)
            ctx.scaleBy(x: half, y: half)
            draw(ctx)
        }
    }

    static func glow(_ stops: [(CGFloat, CGFloat)], pixels: Int) -> SKTexture {
        disc(pixels: pixels) { ctx in
            let colors = stops.map { CGColor(red: 1, green: 1, blue: 1, alpha: $0.1) }
            let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray,
                                      locations: stops.map { $0.0 })!
            ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: 1, options: [])
        }
    }

    static let dot = disc(pixels: 32) { ctx in
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: -1, y: -1, width: 2, height: 2))
    }
}
