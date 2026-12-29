//
//  LeaderboardButton.swift
//  Gravity Putt
//

import SpriteKit

final class LeaderboardButton: SKNode {
    var isEnabled = false {
        didSet { alpha = isEnabled ? 1 : 0.65 }
    }

    private static let icon = CircleRenderer.disc(pixels: 128) { ctx in
        ctx.setFillColor(red: 0.38, green: 0.20, blue: 0.76, alpha: 0.85)
        ctx.setStrokeColor(red: 0.9, green: 0.83, blue: 1, alpha: 1)
        ctx.setLineWidth(0.085)
        ctx.addEllipse(in: CGRect(x: -0.93, y: -0.93, width: 1.86, height: 1.86))
        ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.setLineCap(.round)
        ctx.setLineWidth(0.19)
        for (i, height) in [CGFloat(0.09), 0.44, 0.23].enumerated() {
            let x = CGFloat(i - 1) * 0.32
            ctx.move(to: CGPoint(x: x, y: -0.33))
            ctx.addLine(to: CGPoint(x: x, y: height))
        }
        ctx.strokePath()
    }

    override init() {
        super.init()
        let side = Design.leaderboardButtonSize
        addChild(SKSpriteNode(texture: Self.icon, size: CGSize(width: side, height: side)))
        alpha = 0.65
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
