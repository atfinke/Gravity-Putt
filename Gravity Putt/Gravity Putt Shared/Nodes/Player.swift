//
//  Player.swift
//  Gravity Putt
//

import SpriteKit

final class Player: SKNode {
    private let rim: SKSpriteNode
    var rimAlpha: CGFloat { rim.alpha }

    static func makeRim(diameter: CGFloat) -> SKSpriteNode {
        let size = diameter * 1.25
        let rim = SKSpriteNode(texture: CircleRenderer.dot, size: CGSize(width: size, height: size))
        rim.color = SKColor(red: 0.14, green: 0.09, blue: 0.32, alpha: 1)
        rim.colorBlendFactor = 1
        rim.zPosition = -0.5
        rim.alpha = 0
        return rim
    }

    private static let glow = CircleRenderer.glow([(0, 0.65), (0.27, 0.28), (0.52, 0.09), (1, 0)],
                                                  pixels: 96)

    init(radius: CGFloat) {
        let diameter = 2 * (radius + 2)
        rim = Self.makeRim(diameter: diameter)
        super.init()
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.affectedByGravity = false
        body.fieldBitMask = SpriteCategory.none
        body.collisionBitMask = SpriteCategory.player
        body.categoryBitMask = SpriteCategory.player
        body.mass = 0.15
        body.linearDamping = 0
        body.angularDamping = 1
        body.friction = 0.95
        physicsBody = body

        let halo = SKSpriteNode(texture: Player.glow, size: CGSize(width: 54, height: 54))
        halo.blendMode = .add
        halo.zPosition = -1
        addChild(halo)
        addChild(rim)
        addChild(SKSpriteNode(texture: CircleRenderer.dot, size: CGSize(width: diameter, height: diameter)))
        zPosition = ZPosition.player.rawValue
    }

    // Separate the ball from a bright surface, leaving a clean silhouette in open sky.
    func updateRim(clearance: CGFloat) {
        rim.alpha = 0.85 * min(1, max(0, (25 - clearance) / 16))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
