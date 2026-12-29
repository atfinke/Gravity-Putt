//
//  StarDepthNode.swift
//  Gravity Putt
//

import SpriteKit

/// One repeating plane. Tile count is a function of the viewport, never
/// the number of holes played or the distance traveled up or down.
final class StarDepthNode: SKNode {
    private let texture: SKTexture
    private let parallax: CGFloat
    private var extent = CGSize.zero

    init(texture: SKTexture, parallax: CGFloat) {
        self.texture = texture
        self.parallax = parallax
        super.init()
        zPosition = ZPosition.stars.rawValue
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func cover(_ viewport: CGSize) {
        let size = texture.size()
        let columns = Int(ceil(viewport.width / size.width)) + 1
        let rows = Int(ceil(viewport.height / size.height)) + 1
        extent = viewport
        if children.count != columns * rows {
            removeAllChildren()
            for _ in 0..<(columns * rows) {
                let tile = SKSpriteNode(texture: texture)
                tile.anchorPoint = .zero
                addChild(tile)
            }
        }
        for (index, tile) in children.enumerated() {
            tile.position = CGPoint(x: CGFloat(index % columns) * size.width,
                                    y: CGFloat(index / columns) * size.height)
        }
    }

    func follow(_ center: CGPoint, zoom: CGFloat = 1) {
        // Distant stars barely change size as the camera pulls back.
        // Scale the tiled plane and its offset about the same camera center.
        let scale = zoom + parallax * (1 - zoom)
        if xScale != scale { setScale(scale) }

        func origin(_ value: CGFloat, _ span: CGFloat, _ tile: CGFloat) -> CGFloat {
            let offset = value * parallax - span / 2
            let wrapped = offset - floor(offset / tile) * tile
            return value - span / 2 * scale - wrapped * scale
        }
        let size = texture.size()
        position = CGPoint(x: origin(center.x, extent.width, size.width),
                           y: origin(center.y, extent.height, size.height))
    }
}
