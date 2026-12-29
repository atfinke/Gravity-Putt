//
//  GameScene+ContactDelegate.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/4/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit

extension GameScene: SKPhysicsContactDelegate {

    // MARK: - SKPhysicsContactDelegate -

    private func type<T: Any>(type: T.Type, in contact: SKPhysicsContact) -> T? {
        if let a = contact.bodyA.node as? T {
            return a
        } else if let b = contact.bodyB.node as? T {
            return b
        } else {
            return nil
        }
    }

    func didBegin(_ contact: SKPhysicsContact) {
        if let planet = type(type: Planet.self, in: contact) {
            contactPlanet = planet
            guard let magnitude = player.physicsBody?.velocity.magnitude() else { fatalError() }
            // Contact can recur as the ball settles. A head-on hit can also
            // have very little velocity left by the time SpriteKit reports it.
            guard !isPlayerReadyForHit, impactPlanet == nil,
                  magnitude >= 4 || contact.collisionImpulse > 0 else { return }
            impactPlanet = planet
            let normalized = min(1, magnitude / 90)
            planet.showImpact(at: planet.convert(contact.contactPoint, from: self), strength: normalized)
            hapticsUtility.playHitPlanet(normalizedImpact: normalized)
        }
    }

    func didEnd(_ contact: SKPhysicsContact) {
        if let planet = type(type: Planet.self, in: contact), contactPlanet === planet {
            contactPlanet = nil
        }
    }

}

#if os(iOS)
import UIKit

extension GameScene {
    /// Only the white center gets extra headroom during the stationary ace hold.
    /// The SpriteKit ball and celebration stay complete on SDR displays.
    func highlightAce(at worldPoint: CGPoint) {
        guard #available(iOS 26.0, *), Thread.isMainThread,
              let view = view, view.scene === self, let screen = view.window?.windowScene?.screen,
              screen.potentialEDRHeadroom > 1,
              !view.isPaused, !isPaused, !UIAccessibility.isReduceMotionEnabled,
              !cameraNode.hasActions(), cameraNode.xScale == 1, cameraNode.yScale == 1,
              player.physicsBody?.velocity == .zero,
              player.position.distance(to: worldPoint) < 0.1 else { return }

        let center = convertPoint(toView: worldPoint)
        guard view.bounds.contains(center) else { return }
        // Four world units across, inside the ball's 14-unit white disc.
        let diameter = center.distance(to: convertPoint(toView: worldPoint + CGPoint(x: 4, y: 0)))
        let glint = CALayer()
        glint.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        glint.position = center
        glint.cornerRadius = diameter / 2
        glint.preferredDynamicRange = .constrainedHigh
        glint.backgroundColor = UIColor(red: 1, green: 0.99, blue: 0.96, alpha: 1, linearExposure: 1.2).cgColor
        glint.opacity = 0

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 0]
        fade.keyTimes = [0, 0.3, 1]
        fade.timingFunctions = [.init(name: .easeInEaseOut), .init(name: .easeInEaseOut)]
        fade.duration = 0.15
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak glint] in glint?.removeFromSuperlayer() }
        view.layer.addSublayer(glint)
        glint.add(fade, forKey: "ace")
        CATransaction.commit()
    }
}
#endif
