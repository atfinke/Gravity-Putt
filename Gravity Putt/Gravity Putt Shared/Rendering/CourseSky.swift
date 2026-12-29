//
//  CourseSky.swift
//  Gravity Putt
//

import SpriteKit

/// A saved course has one sequence, independent of planet placement and frame rate.
/// Only the current four colors are retained, even on very long courses.
struct SkyRoute: Equatable {
    enum Hue: Int, CaseIterable { case indigo, midnight, violet, plum }

    let seed: UInt32
    private var state: UInt64
    private var order = Hue.allCases
    private var index = 1
    private(set) var start = 1
    private(set) var length = 0
    private(set) var from = Hue.indigo
    var to: Hue { order[index] }

    init(seed: UInt32) {
        self.seed = seed
        state = UInt64(seed)
        shuffle(from: 1) // Always open on Indigo.
        chooseLength()
    }

    mutating func seek(to hole: Int) {
        if hole < start { self = SkyRoute(seed: seed) }
        while hole - start >= length {
            start += length
            from = to
            index += 1
            if index == order.count {
                // Avoid A→A and A→B→A at the join. Change the opening pair
                // and don't replay the last three colors in the same order.
                let previous = order
                index = 0
                repeat {
                    shuffle(from: 0)
                } while previous.suffix(2).contains(order[0]) || order[1] == from
                    || order.prefix(2) == previous.prefix(2) || order.prefix(3) == previous.suffix(3)
            }
            chooseLength()
        }
    }

    func fraction(at hole: Int) -> CGFloat {
        CGFloat(hole - start) / CGFloat(length)
    }

    private mutating func chooseLength() {
        // Give the blue-to-warm shifts more distance to breathe.
        switch (from, to) {
        case (.midnight, .plum), (.plum, .midnight): length = draw(8...9)
        case (.midnight, .violet), (.violet, .midnight): length = draw(7...9)
        default: length = draw(6...7)
        }
    }

    // Keep the shuffle reproducible across launches and Swift versions.
    private mutating func shuffle(from first: Int) {
        for i in stride(from: order.count - 1, to: first, by: -1) {
            let other = draw(first...i)
            order.swapAt(i, other)
        }
    }

    private mutating func draw(_ range: ClosedRange<Int>) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return range.lowerBound + Int(state >> 32) % range.count
    }
}

final class CourseSky: SKNode {
    static let background = SKColor(red: 14 / 255, green: 6 / 255, blue: 27 / 255, alpha: 1)
    private static let skies = [
        gradient([16, 12, 38], [17, 8, 32], [14, 6, 27]), // Indigo
        gradient([6, 19, 41], [8, 14, 34], [11, 8, 29]),  // Midnight
        gradient([26, 8, 44], [22, 7, 35], [16, 5, 29]),  // Violet
        gradient([31, 8, 31], [25, 7, 29], [19, 6, 26])   // Plum
    ]

    var route = SkyRoute(seed: .random(in: .min ... .max))
    private let base = SKSpriteNode()
    private let tint = SKSpriteNode()

    override init() {
        super.init()
        base.blendMode = .replace
        tint.zPosition = 1
        addChild(base)
        addChild(tint)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func resize(to size: CGSize) {
        // Overscan keeps subpixel camera movements clear of the texture edge.
        base.size = size.scaleComponents(by: 1.02)
        tint.size = base.size
    }

    func show(hole: Int) {
        route.seek(to: hole)
        tint.removeAllActions()
        base.texture = Self.skies[route.from.rawValue]
        tint.texture = Self.skies[route.to.rawValue]
        tint.alpha = route.fraction(at: hole)
    }

    func glide(to hole: Int, after hold: TimeInterval, duration: TimeInterval) {
        // At the end of a leg, fade all the way to the destination. Only then
        // does show(hole:) promote it to the base and select the next tint.
        let fade = SKAction.fadeAlpha(to: route.fraction(at: hole), duration: duration)
        fade.timingFunction = Design.levelTransitionTimingFunction
        tint.run(.sequence([.wait(forDuration: hold), fade]))
    }

    private static func gradient(_ top: SIMD3<Double>, _ middle: SIMD3<Double>,
                                 _ bottom: SIMD3<Double>) -> SKTexture {
        CircleRenderer.texture(width: 768, height: 384) { context in
            let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
            // Use the same subtle dither in every sky so dark gradients stay
            // smooth and the grain remains stationary throughout a crossfade.
            var seed: UInt64 = 65213
            for row in 0..<context.height {
                let y = Double(row) / Double(context.height - 1)
                for column in 0..<context.width {
                    let x = Double(column) / Double(context.width - 1)
                    let t = 0.85 * y + 0.15 * x
                    let color = middle + (top - middle) * max(0, 1 - t / 0.52)
                        + (bottom - middle) * max(0, (t - 0.52) / 0.48)
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let grain = (Double(seed >> 40) / 16777216 - 0.5) * 2.5
                    let offset = context.bytesPerRow * row + column * 4
                    pixels[offset] = UInt8((color.x + grain).rounded())
                    pixels[offset + 1] = UInt8((color.y + grain).rounded())
                    pixels[offset + 2] = UInt8((color.z + grain).rounded())
                    pixels[offset + 3] = 255
                }
            }
        }
    }
}
