//
//  ShotTrail.swift
//  Gravity Putt
//

import SpriteKit

/// Dots are sampled in world space, so a fast putt draws the same line
/// regardless of refresh rate. Long orbits reuse the oldest dot.
final class ShotTrail: SKNode {
    static let capacity = 96
    private(set) var count = 0
    private var dots = [SKSpriteNode]()
    private var nextIndex = 0
    private var previous: CGPoint?

    override init() {
        super.init()
        zPosition = ZPosition.playerPath.rawValue
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func start(at origin: CGPoint) {
        removeAllActions()
        alpha = 1
        for dot in dots { dot.isHidden = true }
        count = 0
        nextIndex = 0
        previous = origin
    }

    func follow(_ ball: CGPoint, tee: CGPoint, cup: CGPoint? = nil,
                surfaceClearance: CGFloat = .infinity) {
        guard let start = previous else { return }
        let delta = ball - start
        let spacing = Design.playerPathSpacing
        let square = delta.x * delta.x + delta.y * delta.y
        if square >= spacing * spacing {
            let length = sqrt(square)
            let step = delta.scaleComponents(by: spacing / length)
            let clearance = Design.goalRadius * Design.goalAsStartScale + spacing
            var point = start
            for _ in 0..<min(Int(length / spacing), Self.capacity) {
                point = point + step
                if count > 0 || point.distance(to: tee) > clearance { stamp(at: point) }
            }
            previous = point
        }
        // Clear the path through the cup, and give the impact wave room at a surface.
        // Older points keep the softest style without animating the whole trail.
        let nearSurface = min(1, max(0, (32 - surfaceClearance) / 24))
        let gap = 11 + nearSurface * 16
        let updated = square >= spacing * spacing ? 13 : 3
        for age in 0..<min(updated, count) {
            let dot = dots[(nextIndex - 1 - age + Self.capacity) % Self.capacity]
            let amount = CGFloat(age) / 12
            var opacity = 0.94 - 0.32 * amount
            if age < 3 {
                let separation = dot.position.distance(to: ball)
                opacity *= min(1, max(0, (separation - gap) / (6 + 8 * nearSurface)))
            }
            if let cup = cup {
                let outside = dot.position.distance(to: cup) - Design.goalRadius
                opacity *= min(1, max(0, (outside - 2) / 14))
            }
            dot.alpha = opacity
            if updated == 13 { dot.setScale(1 - 0.19 * amount) }
        }
    }

    private func stamp(at position: CGPoint) {
        if nextIndex == dots.count {
            let diameter = Design.playerPathNodeRadius * 2
            let node = SKSpriteNode(texture: CircleRenderer.dot, size: CGSize(width: diameter, height: diameter))
            dots.append(node)
            addChild(node)
        }
        let dot = dots[nextIndex]
        dot.isHidden = false
        dot.position = position
        count = min(count + 1, Self.capacity)
        dot.alpha = 0.62
        dot.setScale(0.81)
        nextIndex = (nextIndex + 1) % Self.capacity
    }

    func finish() {
        previous = nil
        if count > 0 {
            run(.fadeOut(withDuration: 0.32), withKey: "fade")
        }
    }
}
