//
//  Planet.swift
//  Gravity Putt iOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit

class Planet: SKNode, Codable {

    // MARK: - Properties -

    let radius: CGFloat
    let color: SKColor
    private let halo: SKSpriteNode
    private static let restingGlow: CGFloat = 0.8
    private let fieldRadius: CGFloat

    let gravityField: SKFieldNode = {
        let field = SKFieldNode.radialGravityField()
        field.strength = Design.planetFieldStrength
        field.categoryBitMask = SpriteCategory.player
        return field
    }()

    init(radius: CGFloat, color: SKColor) {
        self.radius = radius
        self.color = color
        fieldRadius = radius * 3
        gravityField.region = SKRegion(radius: Float(fieldRadius))
        halo = SKSpriteNode(texture: PlanetArtwork.field, color: color,
                            size: CGSize(width: 2 * fieldRadius, height: 2 * fieldRadius))
        halo.alpha = Self.restingGlow
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        // Keep every glow behind every surface, regardless of sibling sorting.
        halo.zPosition = -500
        let surface = SKSpriteNode(texture: PlanetArtwork.surface(color),
                                   size: CGSize(width: 2 * radius, height: 2 * radius))
        super.init()
        addChild(halo)
        addChild(surface)

        let physicsBody = SKPhysicsBody(circleOfRadius: radius)
        physicsBody.isDynamic = false
        physicsBody.affectedByGravity = false
        physicsBody.allowsRotation = false
        physicsBody.friction = 0.95
        physicsBody.collisionBitMask = SpriteCategory.player
        physicsBody.contactTestBitMask = SpriteCategory.player

        zPosition = ZPosition.planet.rawValue

        if Debugging.isPlanetInteractionOn {
            self.physicsBody = physicsBody
            addChild(gravityField)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // Every planet stays bright. Its field brightens a little as the ball approaches.
    func illuminate(offset delta: CGPoint) {
        let d2 = delta.x * delta.x + delta.y * delta.y
        let proximity = max(0, 1 - d2 / (fieldRadius * fieldRadius))
        let alpha = Self.restingGlow + (1 - Self.restingGlow) * proximity
        if abs(halo.alpha - alpha) > 0.001 {
            halo.removeAction(forKey: "settle")
            halo.alpha = alpha
        }
    }

    func settleGlow() {
        guard halo.alpha > Self.restingGlow + 0.001 else { return }
        let settle = SKAction.fadeAlpha(to: Self.restingGlow, duration: 0.32)
        settle.timingMode = .easeOut
        halo.run(settle, withKey: "settle")
    }

    func showImpact(at point: CGPoint, strength: CGFloat) {
        // Start outside the ball so the first frame reads even at the widest zoom.
        let side: CGFloat = 60 + 18 * strength
        let ring = SKSpriteNode(texture: PlanetArtwork.ripple, size: CGSize(width: side, height: side))
        ring.position = point
        ring.zPosition = 1
        ring.alpha = 0.78 + 0.16 * strength
        ring.setScale(34 / side)
        addChild(ring)
        let expand = SKAction.scale(to: 1, duration: 0.36)
        expand.timingMode = .easeOut
        let fade = SKAction.sequence([.wait(forDuration: 0.06), .fadeOut(withDuration: 0.30)])
        ring.run(.sequence([.group([expand, fade]), .removeFromParent()]))
    }

    // MARK: - Codable -

    enum CodingKeys: String, CodingKey {
        case radius
        case color
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(radius, forKey: .radius)
        try container.encode(SKCodableColor(color), forKey: .color)
    }

    public required convenience init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let radius = try values.decode(CGFloat.self, forKey: .radius)
        let color = try values.decode(SKCodableColor.self, forKey: .color)
        self.init(radius: radius, color: color.color)
    }

}
