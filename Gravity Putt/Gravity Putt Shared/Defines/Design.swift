//
//  Design.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/4/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import CoreGraphics
import Foundation

struct Design {
    // Keep saved layouts and physics independent of window size and posture.
    static let courseSize = CGSize(width: 1000, height: 800)

    static let maximumZoom: CGFloat = 1.6

    static let leaderboardButtonSize: CGFloat = 28

    static let playerRadius: CGFloat = 5

    static let goalRadius: CGFloat = 40.0
    static let goalFieldStrength: Float = 2
    static let goalAsStartScale: CGFloat = 0.5

    static let playerPathNodeRadius: CGFloat = 3
    static let playerPathSpacing: CGFloat = 15

    static let planetFieldStrength: Float = 1.2

    static let minimumPull: CGFloat = 12
    static let maximumPull: CGFloat = 200

    static let captureHold: TimeInterval = 0.18
    static let levelTransitionDuration: TimeInterval = 1.42
    static let levelTransitionTimingFunction: (Float) -> Float = { t in t * t * (3 - 2 * t) }
}

// World coordinates retain their aspect ratio while the viewport fills the view.
// Extra space is visible world, not a change to the course or its physics.
struct GameViewport {
    let sceneSize: CGSize
    let unitsPerPoint: CGFloat

    init?(viewSize: CGSize, courseSize: CGSize) {
        guard viewSize.width.isFinite, viewSize.height.isFinite,
              viewSize.width > 0, viewSize.height > 0,
              courseSize.width > 0, courseSize.height > 0 else { return nil }
        unitsPerPoint = max(courseSize.width / viewSize.width,
                            courseSize.height / viewSize.height)
        sceneSize = CGSize(width: viewSize.width * unitsPerPoint,
                           height: viewSize.height * unitsPerPoint)
    }
}
