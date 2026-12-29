//
//  GameScene+Mouse.swift
//  Gravity Putt macOS
//
//  Created by Andrew Finke on 3/16/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit

extension GameScene {
    
    private func isOverBack(_ point: CGPoint) -> Bool {
        !backLabel.isHidden && abs(point.x - backLabel.position.x) <= 44 * backLabel.xScale &&
            abs(point.y - backLabel.position.y) <= 22 * backLabel.yScale
    }

    func inputDown(sceneLocation: CGPoint, cameraLocation: CGPoint) {
        pressedBack = false
        pressedAction = nil
        isTargetingInput = false
        if unlockLevelsNode.parent != nil {
            let point = unlockLevelsNode.convert(cameraLocation, from: cameraNode)
            pressedAction = unlockLevelsNode.action(at: point)
            return
        }
        guard canPlay else { return }
        if isOverBack(cameraLocation) {
            pressedBack = true
            return
        }
        #if !os(tvOS)
        let padding = 20 * scoreNode.xScale
        if !scoreNode.isHidden && scoreNode.calculateAccumulatedFrame()
            .insetBy(dx: -padding, dy: -padding).contains(cameraLocation) {
            showLeaderboard()
            return
        }
        #endif
        isTargetingInput = true
        #if os(tvOS)
        setTargeting(startLocation: sceneLocation + CGPoint(x: 0, y: -levelSize.height/2 + 100))
        #else
        setTargeting(startLocation: sceneLocation)
        #endif
    }
    
    func inputMoved(sceneLocation: CGPoint, cameraLocation: CGPoint) {
        guard isTargetingInput else { return }
        guard canPlay else { return }

        #if os(tvOS)
        setTargeting(pullBackLocation: sceneLocation + CGPoint(x: 0, y: -levelSize.height/2 + 100))
        #else
        setTargeting(pullBackLocation: sceneLocation)
        #endif
    }
    
    func inputUp(sceneLocation: CGPoint, cameraLocation: CGPoint) {
        if pressedBack {
            pressedBack = false
            if isOverBack(cameraLocation) { leavePreview() }
            return
        }
        if let action = pressedAction {
            pressedAction = nil
            let point = unlockLevelsNode.convert(cameraLocation, from: cameraNode)
            guard unlockLevelsNode.parent != nil, unlockLevelsNode.action(at: point) == action else { return }
            switch action {
            case .buy: store.purchase()
            case .restore: store.restore()
            case .retry: store.loadPrice()
            case .play: playForItSelected()
            }
            return
        }
        guard isTargetingInput else { return }
        isTargetingInput = false
        guard canPlay else { return }

        #if os(tvOS)
        finishedTargeting(pullBackLocation: sceneLocation + CGPoint(x: 0, y: -levelSize.height/2 + 100))
        #else
        finishedTargeting(pullBackLocation: sceneLocation)
        #endif
    }
    
    private func inputCancelled() {
        pressedBack = false
        pressedAction = nil
        isTargetingInput = false
        aimAssist.run(.fadeOut(withDuration: 0.15))
    }
}

#if os(macOS)

extension GameScene {
    override func mouseDown(with event: NSEvent) {
        inputDown(sceneLocation: event.location(in: self),
                  cameraLocation: event.location(in: cameraNode))
    }
    
    override func mouseDragged(with event: NSEvent) {
        inputMoved(sceneLocation: event.location(in: self),
                   cameraLocation: event.location(in: cameraNode))
    }
    
    override func mouseUp(with event: NSEvent) {
        inputUp(sceneLocation: event.location(in: self),
                cameraLocation: event.location(in: cameraNode))
    }
}

#else

extension GameScene {
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        inputDown(sceneLocation: touch.location(in: self),
                  cameraLocation: touch.location(in: cameraNode))
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        inputMoved(sceneLocation: touch.location(in: self),
                   cameraLocation: touch.location(in: cameraNode))
    }
    
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        inputUp(sceneLocation: touch.location(in: self),
                cameraLocation: touch.location(in: cameraNode))
    }
    
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        inputCancelled()
    }
}
#endif
