//
//  Goal.swift
//  Gravity Putt
//

import SpriteKit

final class Goal: SKNode {
    let borderNode: SKSpriteNode
    let innerNode: SKSpriteNode
    let label = SKLabelNode()
    let gravityField = SKFieldNode.radialGravityField()

    private static let mint = SKColor(red: 0.31, green: 1, blue: 0.63, alpha: 1)
    private static let segments = CircleRenderer.disc(pixels: 320) { ctx in
        ctx.setLineCap(.round)
        ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.setLineWidth(0.135)
        for i in 0..<4 {
            let middle = CGFloat(i) * .pi / 2
            ctx.addArc(center: .zero, radius: 0.86, startAngle: middle - 0.45,
                       endAngle: middle + 0.45, clockwise: false)
            ctx.strokePath()
        }
    }

    private static let ripple = CircleRenderer.disc(pixels: 256) { ctx in
        ctx.setStrokeColor(red: 0.59, green: 1, blue: 0.79, alpha: 0.75)
        ctx.setLineCap(.round)
        ctx.setLineWidth(0.052)
        for i in 0..<4 {
            let middle = CGFloat(i) * .pi / 2
            ctx.addArc(center: .zero, radius: 0.88, startAngle: middle - 0.54,
                       endAngle: middle + 0.54, clockwise: false)
            ctx.strokePath()
        }
    }

    private static let glow = CircleRenderer.glow([
        (0, 0.065), (0.32, 0.085), (0.45, 0.13), (0.7, 0.045), (1, 0)
    ], pixels: 160)

    static let glint = CircleRenderer.disc(pixels: 64) { ctx in
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        ctx.move(to: CGPoint(x: 0, y: 1))
        for (x, y) in [(0.84, 0.0), (0.0, -1.0), (-0.84, 0.0), (0.0, 1.0)] {
            ctx.addQuadCurve(to: CGPoint(x: x, y: y), control: .zero)
        }
        ctx.fillPath()
    }

    init(levelNumber: Int) {
        let radius = Design.goalRadius
        borderNode = SKSpriteNode(texture: Goal.segments, color: Goal.mint,
                                  size: CGSize(width: radius * 2.1, height: radius * 2.1))
        borderNode.colorBlendFactor = 1
        borderNode.zPosition = 1
        innerNode = SKSpriteNode(texture: Goal.glow, color: Goal.mint, size: CGSize(width: 170, height: 170))
        innerNode.colorBlendFactor = 1
        innerNode.blendMode = .add
        innerNode.zPosition = -1

        label.verticalAlignmentMode = .center
        label.zPosition = 2
        label.attributedText = .stylized(string: levelNumber.description, size: 27, weight: .bold, rounded: true)
        if label.frame.width > 37 { label.setScale(37 / label.frame.width) }

        super.init()
        gravityField.strength = Design.goalFieldStrength
        gravityField.categoryBitMask = SpriteCategory.player
        gravityField.minimumRadius = Float(radius)
        gravityField.region = SKRegion(radius: Float(radius * 2))
        addChild(gravityField)
        addChild(borderNode)
        addChild(innerNode)
        addChild(label)
        zPosition = ZPosition.goal.rawValue
        borderNode.run(.repeatForever(.rotate(byAngle: -.pi, duration: 30)))
    }

    func makeDecorative() {
        gravityField.removeFromParent()
        label.removeFromParent()
        borderNode.removeAllActions()
    }

    /// The completed cup becomes the next tee. Let the four arcs settle
    /// into the same orientation and scale as a tee restored from a save.
    func becomeTee(duration: TimeInterval, ace: Bool) {
        makeDecorative()
        // Give contact its own quick beat before the slower camera move.
        let beat = min(0.10, duration)
        let pulse = SKAction.scale(to: ace ? 1.14 : 1.07, duration: beat)
        pulse.timingMode = .easeOut
        let shrink = SKAction.scale(to: Design.goalAsStartScale, duration: duration - beat)
        shrink.timingFunction = Design.levelTransitionTimingFunction
        let quarterTurn = CGFloat.pi / 2
        let target = floor(borderNode.zRotation / quarterTurn) * quarterTurn
        let settle = SKAction.group([
            .rotate(toAngle: target, duration: duration),
            .colorize(with: .white, colorBlendFactor: 1, duration: duration)
        ])
        settle.timingFunction = Design.levelTransitionTimingFunction
        borderNode.run(.group([.sequence([pulse, shrink]), settle]))

        let lifetime = min(duration, ace ? 0.44 : 0.36)
        innerNode.run(.sequence([.fadeOut(withDuration: lifetime), .removeFromParent()]))
        let wave = SKSpriteNode(texture: Self.ripple, size: CGSize(width: 94, height: 94))
        wave.zRotation = borderNode.zRotation
        addChild(wave)
        let expand = SKAction.scale(to: ace ? 1.82 : 1.60, duration: lifetime)
        expand.timingMode = .easeOut
        let fade = SKAction.sequence([.wait(forDuration: lifetime * 0.18), .fadeOut(withDuration: lifetime * 0.82)])
        wave.run(.sequence([.group([expand, fade]), .removeFromParent()]))
        if ace { sparkle() }
    }

    // Start outside the expanding rim so each glint keeps a distinct silhouette.
    private func sparkle() {
        for i in 0..<6 {
            let angle = CGFloat(i) * .pi / 3 + 0.32
            let direction = CGPoint(x: cos(angle), y: sin(angle))
            let bright = i.isMultiple(of: 2)
            let side: CGFloat = bright ? 21 : 16
            let star = SKSpriteNode(texture: Self.glint, color: bright ? .white : Self.mint,
                                    size: CGSize(width: side, height: side))
            star.colorBlendFactor = 1
            star.position = direction.scaleComponents(by: 56)
            star.setScale(0.18)
            star.alpha = 0
            star.zPosition = 3
            addChild(star)
            let drift = SKAction.move(to: direction.scaleComponents(by: bright ? 98 : 86), duration: 0.50)
            drift.timingMode = .easeOut
            let fade = SKAction.sequence([.fadeIn(withDuration: 0.04), .wait(forDuration: 0.14),
                                          .fadeOut(withDuration: 0.32)])
            let twinkle = SKAction.sequence([.scale(to: 1, duration: 0.08), .scale(to: 0.32, duration: 0.42)])
            star.run(.sequence([.wait(forDuration: bright ? 0 : 0.04),
                                .group([drift, fade, twinkle]), .removeFromParent()]))
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
