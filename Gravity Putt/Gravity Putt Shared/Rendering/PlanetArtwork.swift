//
//  PlanetArtwork.swift
//  Gravity Putt
//

import SpriteKit

enum PlanetArtwork {
    // Keep an open range around the green cup. A hole draws without replacement.
    static let palette: [SKColor] = [
        SKColor(red: 0.43, green: 0.32, blue: 1.00, alpha: 1),
        SKColor(red: 1.00, green: 0.24, blue: 0.41, alpha: 1),
        SKColor(red: 0.11, green: 0.61, blue: 1.00, alpha: 1),
        SKColor(red: 1.00, green: 0.64, blue: 0.13, alpha: 1),
        SKColor(red: 0.90, green: 0.26, blue: 0.79, alpha: 1),
        SKColor(red: 1.00, green: 0.39, blue: 0.22, alpha: 1)
    ]

    // Preserve the resting brightness and reserve some headroom for a flyby.
    static let field = CircleRenderer.glow([
        (0, 0), (0.25, 0), (0.33, 0.60), (0.38, 0.425),
        (0.5, 0.25), (0.70, 0.125), (0.88, 0.05), (1, 0)
    ], pixels: 256)

    static let ripple = CircleRenderer.disc(pixels: 128) { ctx in
        ctx.setLineWidth(0.075)
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.strokeEllipse(in: CGRect(x: -0.94, y: -0.94, width: 1.88, height: 1.88))
    }

    // Fixed production palette. A memory-pressure eviction halfway through
    // a putt must not force us to repaint the next hole on its first frame.
    private static let surfaces = Dictionary(uniqueKeysWithValues: palette.map { ($0, render($0)) })

    static func surface(_ color: SKColor) -> SKTexture {
        // Keep arbitrary colors from older saves for the lifetime of that
        // planet only. Never grow the shared palette with course progress.
        surfaces[color] ?? render(color)
    }

    private static func render(_ color: SKColor) -> SKTexture {
        CircleRenderer.disc(pixels: 512) { ctx in
            let rgb = color.rgba()
            func shade(_ base: CGFloat, _ light: CGFloat) -> CGColor {
                CGColor(red: rgb.red * base + light, green: rgb.green * base + light,
                        blue: rgb.blue * base + light, alpha: 1)
            }

            // A constant-width rim and a few cut-paper curves, in the same
            // unit circle as the collision boundary. All lighting is baked.
            ctx.setFillColor(shade(0.23, 0.77))
            ctx.fillEllipse(in: CGRect(x: -1, y: -1, width: 2, height: 2))
            ctx.addEllipse(in: CGRect(x: -0.939, y: -0.939, width: 1.878, height: 1.878))
            ctx.clip()
            let gradient = CGGradient(colorsSpace: CircleRenderer.colorSpace,
                                      colors: [shade(0.75, 0.25), shade(1, 0), shade(0.75, 0)] as CFArray,
                                      locations: [0, 0.49, 1])!
            ctx.drawLinearGradient(gradient, start: CGPoint(x: -0.57, y: 0.79),
                                   end: CGPoint(x: 0.57, y: -0.79), options: [])

            // Give each hue its own axial tilt. The bands follow the limb.
            let tilt = (rgb.blue - rgb.red) * 0.62
            ctx.rotate(by: tilt)
            func band(_ height: CGFloat, _ width: CGFloat, _ opacity: CGFloat) {
                ctx.move(to: CGPoint(x: -1, y: height + 0.37))
                ctx.addCurve(to: CGPoint(x: 1, y: height + 0.37),
                             control1: CGPoint(x: -0.77, y: height - 0.14),
                             control2: CGPoint(x: 0.77, y: height - 0.14))
                ctx.addCurve(to: CGPoint(x: -1, y: height + 0.37),
                             control1: CGPoint(x: 0.75, y: height - width - 0.14),
                             control2: CGPoint(x: -0.75, y: height - width - 0.14))
                ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: opacity)
                ctx.fillPath()
            }
            // Vary the latitude and spacing without introducing more textures.
            if rgb.blue > 0.7 && rgb.red > 0.7 {
                band(0.35, 0.12, 0.12)
                band(0.14, 0.44, 0.09)
                ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.14)
                ctx.fillEllipse(in: CGRect(x: -0.51, y: -0.22, width: 0.44, height: 0.16))
            } else if rgb.red > 0.95 && rgb.green > 0.5 {
                band(0.52, 0.10, 0.11)
                band(0.26, 0.39, 0.14)
                band(-0.16, 0.08, 0.12)
                band(-0.32, 0.06, 0.08)
            } else if rgb.red > 0.95 && rgb.blue < 0.3 {
                band(0.48, 0.31, 0.10)
                band(-0.16, 0.13, 0.15)
                band(-0.38, 0.28, 0.08)
            } else if rgb.green > 0.5 {
                band(0.54, 0.12, 0.09)
                band(0.28, 0.09, 0.15)
                band(0.10, 0.48, 0.11)
            } else {
                band(0.23, 0.26, 0.115)
                band(-0.07, 0.075, 0.14)
                band(-0.46, 0.17, 0.07)
            }
        }
    }
}
