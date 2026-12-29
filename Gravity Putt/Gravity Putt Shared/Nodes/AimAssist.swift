//
//  AimAssist.swift
//  Gravity Putt
//

import SpriteKit

final class AimAssist: SKNode {
    private static let arrow = CircleRenderer.disc(pixels: 144) { ctx in
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        func chevron() {
            ctx.move(to: CGPoint(x: -0.60, y: -0.28))
            ctx.addLine(to: CGPoint(x: 0, y: 0.28))
            ctx.addLine(to: CGPoint(x: 0.60, y: -0.28))
            ctx.strokePath()
        }
        ctx.setLineWidth(0.54)
        ctx.setStrokeColor(red: 0.06, green: 0.02, blue: 0.16, alpha: 0.6)
        chevron()
        ctx.setLineWidth(0.34)
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        chevron()
    }

    private static let dash = CircleRenderer.texture(width: 32, height: 72) { ctx in
        ctx.setLineCap(.round)
        func stroke() {
            ctx.move(to: CGPoint(x: 16, y: 16))
            ctx.addLine(to: CGPoint(x: 16, y: 56))
            ctx.strokePath()
        }
        ctx.setLineWidth(30)
        ctx.setStrokeColor(red: 0.06, green: 0.02, blue: 0.16, alpha: 0.52)
        stroke()
        ctx.setLineWidth(20)
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        stroke()
    }

    private let tip = SKSpriteNode(texture: AimAssist.arrow, size: CGSize(width: 36, height: 36))
    private let dashes = (0..<8).map { _ in
        SKSpriteNode(texture: AimAssist.dash, size: CGSize(width: 8, height: 18))
    }

    override init() {
        super.init()
        zPosition = ZPosition.aimAssist.rawValue
        addChild(tip)
        for (i, dash) in dashes.enumerated() {
            dash.position.y = -24 - 23 * CGFloat(i)
            dash.anchorPoint.y = 1
            addChild(dash)
        }
        update(tailLength: 0)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // Reuse the same sprites throughout a drag. A partial final dash tracks
    // the finger without rebuilding a path or tessellating an SKShapeNode.
    func update(tailLength: CGFloat) {
        tip.isHidden = tailLength < Design.minimumPull
        let power = min(1, max(0, tailLength / Design.maximumPull))
        tip.position.y = 34 + 8 * power
        for (index, dash) in dashes.enumerated() {
            let length = tailLength + dash.position.y
            dash.isHidden = length <= 0
            if length > 0 {
                dash.yScale = min(1, length / 18)
                dash.alpha = (0.60 + 0.40 * power) * (1 - 0.025 * CGFloat(index))
            }
        }
    }
}
