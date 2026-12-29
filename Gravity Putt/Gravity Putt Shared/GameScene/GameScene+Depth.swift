//
//  GameScene+Depth.swift
//  Gravity Putt
//

import SpriteKit

extension GameScene {
    // Different periods keep the three planes from repeating as a group.
    private static let sky: [(texture: SKTexture, parallax: CGFloat)] = [
        (StarTextureCreator.distant, 0.10),
        (StarTextureCreator.make(width: 1088, height: 896, count: 123,
                                 radius: 1.05, brightness: 0.78, seed: 2), 0.27),
        (StarTextureCreator.make(width: 1408, height: 1024, count: 52,
                                 radius: 1.58, brightness: 0.98, seed: 3), 0.48)
    ]

    func createDepthNodes() {
        for layer in Self.sky {
            let plane = StarDepthNode(texture: layer.texture, parallax: layer.parallax)
            starDepthNodes.append(plane)
            addChild(plane)
        }
        resizeDepthNodes()
    }

    func resizeDepthNodes() {
        let span = size.scaleComponents(by: Design.maximumZoom)
        for plane in starDepthNodes { plane.cover(span) }
        updateDepthNodes(force: true)
    }

    func updateDepthNodes(force: Bool = false) {
        let position = cameraNode.position
        let zoom = cameraNode.xScale
        guard force || position != lastStarCenter || zoom != lastStarZoom else { return }
        for plane in starDepthNodes { plane.follow(position, zoom: zoom) }
        lastStarCenter = position
        lastStarZoom = zoom
    }
}
