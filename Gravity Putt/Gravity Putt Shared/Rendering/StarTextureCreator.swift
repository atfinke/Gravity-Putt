//
//  StarTextureCreator.swift
//  Gravity Putt
//

import SpriteKit

enum StarTextureCreator {
    // The course and the unlock sky share the distant stars.
    static let distant = make(width: 896, height: 768, count: 214, radius: 0.85, brightness: 0.56, seed: 1)

    // A stable sky across launches, independent of course generation.
    static func make(width: Int, height: Int, count: Int, radius: CGFloat,
                     brightness: CGFloat, seed: UInt64) -> SKTexture {
        var state = seed
        func sample() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(state >> 40) / 16777216
        }

        return CircleRenderer.texture(width: width, height: height) { ctx in
            for _ in 0..<count {
                let x = 6 + sample() * CGFloat(width - 12)
                let y = 6 + sample() * CGFloat(height - 12)
                let r = radius * (0.56 + 0.44 * sample())
                let opacity = brightness * (0.5 + sample() * 0.5)
                let tint = sample()
                ctx.setFillColor(red: 0.84 + 0.16 * tint, green: 0.87 + 0.13 * tint,
                                 blue: 1, alpha: opacity)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                if r > 1.35 && tint > 0.6 {
                    // Sparse points of light, well below the size of the ball.
                    ctx.setFillColor(red: 0.86, green: 0.8, blue: 1, alpha: opacity * 0.68)
                    ctx.move(to: CGPoint(x: x, y: y + 4 * r))
                    for (dx, dy) in [(-3, 0), (0, -4), (3, 0), (0, 4)] {
                        ctx.addQuadCurve(to: CGPoint(x: x + CGFloat(dx) * r, y: y + CGFloat(dy) * r),
                                         control: CGPoint(x: x, y: y))
                    }
                    ctx.fillPath()
                }
            }
        }
    }
}
