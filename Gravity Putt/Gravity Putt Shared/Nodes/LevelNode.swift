//
//  LevelNode.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 3/31/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit

class LevelNode: SKNode, Codable {

    // MARK: - Properties -

    let number: Int
    let goalNode: Goal
    let goalRectLocalSpace: SKCircleRect
    let startRectLocalSpace: SKCircleRect
    var localSpacePlanets = [Planet: SKCircleRect]()

    // MARK: - Initialization -

    init(size: CGSize, number: Int) {
        self.number = number

        let goalRadius: CGFloat = Design.goalRadius

        let originX = -size.width / 2
        let originY = -size.height / 2

        let startPositionBoundaryLeftPadding: CGFloat = 70
        // Keep the tee clear of the original lower-left score, even on small displays.
        let topPadding: CGFloat = 50
        let startPositionBoundaryBottomPadding: CGFloat = 165
        let goalPositionBoundaryRightPadding: CGFloat = 70
        let goalPositionBoundaryBottomPadding: CGFloat = 50

        let startMinBoundsPositionX = originX + startPositionBoundaryLeftPadding
        let startMaxBoundsPositionX = originX + (size.width / 4)
        let startBoundsPositionWidth = startMaxBoundsPositionX - startMinBoundsPositionX
        let startMinCenterPositionX = startMinBoundsPositionX + goalRadius
        let startMaxCenterPositionX = startMaxBoundsPositionX - goalRadius

        let startMinBoundsPositionY = originY + startPositionBoundaryBottomPadding
        let startMaxBoundsPositionY = size.height / 2 - topPadding
        let startBoundsPositionHeight = startMaxBoundsPositionY - startMinBoundsPositionY
        let startMinCenterPositionY = startMinBoundsPositionY + goalRadius
        let startMaxCenterPositionY = startMaxBoundsPositionY - goalRadius

        let startPositionBoundaryRect = CGRect(x: startMinBoundsPositionX,
                                               y: startMinBoundsPositionY,
                                               width: startBoundsPositionWidth,
                                               height: startBoundsPositionHeight)

        let goalMinBoundsPositionX = size.width * (1 / 2) * (1 / 3)
        let goalMaxBoundsPositionX = size.width / 2 - goalPositionBoundaryRightPadding
        let goalBoundsPositionWidth = goalMaxBoundsPositionX - goalMinBoundsPositionX
        let goalMinCenterPositionX = goalMinBoundsPositionX + goalRadius
        let goalMaxCenterPositionX = goalMaxBoundsPositionX - goalRadius

        let goalMinBoundsPositionY = originY + goalPositionBoundaryBottomPadding
        let goalMaxBoundsPositionY = size.height / 2 - topPadding
        let goalBoundsPositionHeight = goalMaxBoundsPositionY - goalMinBoundsPositionY
        let goalMinCenterPositionY = goalMinBoundsPositionY + goalRadius
        let goalMaxCenterPositionY = goalMaxBoundsPositionY - goalRadius

        let goalPositionBoundaryRect = CGRect(x: goalMinBoundsPositionX,
                                              y: goalMinBoundsPositionY,
                                              width: goalBoundsPositionWidth,
                                              height: goalBoundsPositionHeight)

        // The opening full pull should bend into the cup. Mirror the arc on
        // some courses, keeping the launch distance and gravity consistent.
        let direction: CGFloat = Bool.random() ? 1 : -1
        let startPositionX = number == 1 ? -345 : CGFloat.random(in: startMinCenterPositionX...startMaxCenterPositionX)
        let startPositionY = number == 1 ? 72 * direction : CGFloat.random(in: startMinCenterPositionY...startMaxCenterPositionY)
        startRectLocalSpace = SKCircleRect(centerX: startPositionX,
                                           centerY: startPositionY,
                                           radius: goalRadius)

        let goalPositionX = number == 1 ? 290 : CGFloat.random(in: goalMinCenterPositionX...goalMaxCenterPositionX)
        let goalPositionY = number == 1 ? -12 * direction : CGFloat.random(in: goalMinCenterPositionY...goalMaxCenterPositionY)
        let goalPosition = CGPoint(x: goalPositionX, y: goalPositionY)
        goalNode = Goal(levelNumber: number)
        goalNode.alpha = 0
        goalNode.position = goalPosition
        goalRectLocalSpace = SKCircleRect(centerX: goalPosition.x,
                                          centerY: goalPosition.y,
                                          radius: goalRadius)

        super.init()

        name = number.description

        vizSize(size: size)
        viz(startBoundary: startPositionBoundaryRect, goalBoundary: goalPositionBoundaryRect)
        vizPossibleGoalPositions(xRange: goalMinCenterPositionX...goalMaxCenterPositionX,
                                 yRange: goalMinCenterPositionY...goalMaxCenterPositionY,
                                 radius: goalRadius)
        let startSafeArea = startRectLocalSpace.insetBy(d: -goalRadius * 0.75)
        let goalSafeArea = goalRectLocalSpace.insetBy(d: -goalRadius * 0.75)
        viz(startSafeArea: startSafeArea.cgRect, goalSafeArea: goalSafeArea.cgRect)

        addChild(goalNode)
        
        if number == 1 {
            // Leave the line to the cup open, but let the shot skim a real gravity field.
            let radius: CGFloat = 84
            let planet = Planet(radius: radius, color: PlanetArtwork.palette[0])
            planet.position = CGPoint(x: -30, y: -135 * direction)
            localSpacePlanets[planet] = SKCircleRect(center: planet.position, radius: radius)
            addChild(planet)
            return
        }

        let layout = PlanetLayout(start: startSafeArea, goal: goalSafeArea,
                                  halfHeight: size.height / 2 - topPadding)
        for (rect, color) in zip(layout.make(), PlanetArtwork.palette.shuffled()) {
            let planet = Planet(radius: rect.radius, color: color)
            planet.position = rect.center
            localSpacePlanets[planet] = rect
            addChild(planet)
            if Debugging.isLevelVizOn {
                viz(planetSafeRect: SKCircleRect(center: rect.center, radius: rect.radius * 1.5).cgRect)
            }
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Helpers -

    func addTee() -> Goal {
        let tee = Goal(levelNumber: 0)
        tee.makeDecorative()
        tee.borderNode.color = .white
        tee.innerNode.removeFromParent()
        tee.borderNode.setScale(Design.goalAsStartScale)
        tee.position = startRectLocalSpace.center
        addChild(tee)
        return tee
    }

    // MARK: - Codable -

    enum CodingKeys: String, CodingKey {
        case number
        case position
        case goalRectLocalSpace
        case startRectLocalSpace
        case localSpacePlanets
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(number, forKey: .number)
        try container.encode(position, forKey: .position)
        try container.encode(goalRectLocalSpace, forKey: .goalRectLocalSpace)
        try container.encode(startRectLocalSpace, forKey: .startRectLocalSpace)
        try container.encode(localSpacePlanets, forKey: .localSpacePlanets)
    }

    required public convenience init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let number = try values.decode(Int.self, forKey: .number)
        let position = try values.decode(CGPoint.self, forKey: .position)
        let goalRectLocalSpace = try values.decode(SKCircleRect.self, forKey: .goalRectLocalSpace)
        let startRectLocalSpace = try values.decode(SKCircleRect.self, forKey: .startRectLocalSpace)
        let localSpacePlanets = try values.decode([Planet: SKCircleRect].self, forKey: .localSpacePlanets)

        self.init(number: number,
                  position: position,
                  goalRectLocalSpace: goalRectLocalSpace,
                  startRectLocalSpace: startRectLocalSpace,
                  localSpacePlanets: localSpacePlanets)
    }

    init(number: Int,
         position: CGPoint,
         goalRectLocalSpace: SKCircleRect,
         startRectLocalSpace: SKCircleRect,
         localSpacePlanets: [Planet: SKCircleRect]) {

        self.number = number
        self.goalRectLocalSpace = goalRectLocalSpace
        self.startRectLocalSpace = startRectLocalSpace
        self.localSpacePlanets = localSpacePlanets

        goalNode = Goal(levelNumber: number)
        goalNode.alpha = 0
        goalNode.position = goalRectLocalSpace.center

        super.init()

        name = number.description

        addChild(goalNode)
        self.position = position

        for (planet, rect) in localSpacePlanets {
            planet.position = rect.center
            addChild(planet)
        }
    }

    // MARK: - Viz -

    private func vizSize(size: CGSize) {
        if !Debugging.isLevelVizOn {
            return
        }
        let viz = SKShapeNode(rectOf: size)
        viz.fillColor = SKColor.blue.withAlphaComponent(0.15)
        addChild(viz)
    }

    private func viz(startBoundary: CGRect, goalBoundary: CGRect) {
        if !Debugging.isLevelVizOn {
            return
        }
        let startPositionBoundaryNode = SKShapeNode(rect: startBoundary)
        startPositionBoundaryNode.fillColor = SKColor.blue.withAlphaComponent(0.5)
        addChild(startPositionBoundaryNode)

        let goalPositionBoundaryNode = SKShapeNode(rect: goalBoundary)
        goalPositionBoundaryNode.fillColor = SKColor.darkGray.withAlphaComponent(0.5)
        addChild(goalPositionBoundaryNode)
    }

    private func viz(planetSafeRect: CGRect) {
        if !Debugging.isLevelVizOn {
            return
        }
        let viz = SKShapeNode(rect: planetSafeRect, cornerRadius: planetSafeRect.width / 2)
        viz.fillColor = SKColor.white.withAlphaComponent(0.1)
        addChild(viz)
    }

    private func viz(startSafeArea: CGRect, goalSafeArea: CGRect) {
        if !Debugging.isLevelVizOn {
            return
        }
        let startViz = SKShapeNode(rect: startSafeArea, cornerRadius: startSafeArea.width / 2)
        startViz.fillColor = SKColor.white.withAlphaComponent(1)
        addChild(startViz)

        let goalViz = SKShapeNode(rect: goalSafeArea, cornerRadius: goalSafeArea.width / 2)
        goalViz.fillColor = SKColor.yellow.withAlphaComponent(0.5)
        addChild(goalViz)
    }

    private func vizPossibleGoalPositions(xRange: ClosedRange<CGFloat>,
                                          yRange: ClosedRange<CGFloat>,
                                          radius: CGFloat) {
        if !Debugging.isLevelVizOn {
            return
        }
        for _ in 0...40 {
            let goalPositionX = CGFloat.random(in: xRange)
            let goalPositionY = CGFloat.random(in: yRange)

            let goalViz = SKShapeNode(circleOfRadius: radius)
            goalViz.strokeColor = .white
            goalViz.position = CGPoint(x: goalPositionX, y: goalPositionY)
            addChild(goalViz)
        }
    }

}

// Plan in coordinates along and across the line of the putt. Only the final
// circles become SpriteKit nodes. Saved holes already contain those circles.
struct PlanetLayout {
    enum Shape: CaseIterable {
        case slingshot, gap, sweep, landing
    }

    let start: SKCircleRect
    let goal: SKCircleRect
    let halfHeight: CGFloat

    func make() -> [SKCircleRect] {
        // The mix is the same on every generated hole after the opener.
        let roll = Int.random(in: 0..<10)
        let count = roll == 0 ? 1 : (roll < 5 ? 2 : 3)
        let shape = count == 1 ? .slingshot : Shape.allCases.randomElement()!
        return make(shape: shape, count: count)
    }

    func make(shape: Shape, count: Int) -> [SKCircleRect] {
        let route = goal.center - start.center
        let length = start.center.distance(to: goal.center)
        let normal = CGPoint(x: -route.y / length, y: route.x / length)

        func circle(_ along: CGFloat, _ across: CGFloat, _ radius: CGFloat) -> SKCircleRect {
            let point = start.center + route.scaleComponents(by: along)
            return SKCircleRect(center: point + normal.scaleComponents(by: across), radius: radius)
        }

        func fits(_ candidate: SKCircleRect, among others: [SKCircleRect]) -> Bool {
            let center = candidate.center
            let r = candidate.radius
            guard abs(center.y) + r <= halfHeight,
                  center.x - r >= start.center.x + 24,
                  center.x + r <= goal.center.x - 24 else { return false }
            let safe = SKCircleRect(center: center, radius: r * 1.5)
            guard !safe.intersects(circleRect: start), !safe.intersects(circleRect: goal) else { return false }
            return !others.contains { center.distance(to: $0.center) <= 1.5 * (r + $0.radius) }
        }

        // Try a complete arrangement before placing any supporting planets.
        // Near an edge, a mirrored or smaller pair can fit the same route.
        var planets = [SKCircleRect]()
        for _ in 0..<10 {
            let side: CGFloat = Bool.random() ? 1 : -1
            let first: SKCircleRect
            var second: SKCircleRect?
            switch shape {
            case .slingshot:
                let r = CGFloat.random(in: 70...104)
                first = circle(.random(in: 0.34...0.60), side * r * .random(in: 1.65...2.15), r)
            case .gap:
                let t = CGFloat.random(in: 0.40...0.60)
                let a = CGFloat.random(in: 54...85)
                let b = CGFloat.random(in: 49...78)
                first = circle(t, side * (a * 1.5 + 4), a)
                second = circle(t + .random(in: -0.10...0.10), -side * (b * 1.5 + 4), b)
            case .sweep:
                let a = CGFloat.random(in: 54...82)
                let b = CGFloat.random(in: 48...76)
                first = circle(.random(in: 0.24...0.36), side * a * .random(in: 2.05...2.55), a)
                second = circle(.random(in: 0.64...0.76), side * b * .random(in: 2.05...2.55), b)
            case .landing:
                let r = CGFloat.random(in: 76...108)
                first = circle(.random(in: 0.38...0.62), side * r * .random(in: 0.25...0.78), r)
            }
            guard fits(first, among: []) else { continue }
            if let second = second {
                guard fits(second, among: [first]) else { continue }
                planets = [first, second]
            } else {
                planets = [first]
            }
            break
        }

        if planets.isEmpty {
            // A steep or edge-hugging route always has room toward the middle.
            let inward: CGFloat = start.center.y + goal.center.y > 0 ? -1 : 1
            planets = [circle(0.5, inward * 122, 64)]
        }

        // Keep the intended shot open. Prefer a simpler hole to squeezing in
        // an extra planet, and never spend a frame retrying without a bound.
        for _ in 0..<20 {
            if planets.count >= count { break }
            let r = CGFloat.random(in: 40...72)
            let x = CGFloat.random(in: (start.center.x + r + 24)...(goal.center.x - r - 24))
            let y = CGFloat.random(in: (-halfHeight + r)...(halfHeight - r))
            let candidate = SKCircleRect(centerX: x, centerY: y, radius: r)
            let offset = candidate.center - start.center
            guard abs(offset.x * normal.x + offset.y * normal.y) > 2 * r else { continue }
            if fits(candidate, among: planets) { planets.append(candidate) }
        }
        return planets
    }
}

// Every round after the opener starts on a real, authored hole. The same
// planets, cup and tee stay in play if the player buys after missing the ace.
extension LevelNode {
    static func courseHole(number: Int, seed: UInt32) -> LevelNode {
        let index = number - 1
        guard index > 0, index.isMultiple(of: RoundProgress.length) else {
            return LevelNode(size: Design.courseSize, number: number)
        }

        let round = index / RoundProgress.length - 1
        let layout = (Int(seed) + round) % challenges.count
        let side: CGFloat = (Int(seed >> 16) + round / challenges.count).isMultiple(of: 2) ? 1 : -1
        let shot = challenges[layout]
        let start = SKCircleRect(centerX: -345, centerY: side * shot.teeY, radius: Design.goalRadius)
        let cup = SKCircleRect(centerX: 330, centerY: side * shot.cupY, radius: Design.goalRadius)
        var planets = [Planet: SKCircleRect]()
        for (x, y, radius, color) in shot.planets {
            let planet = Planet(radius: radius, color: PlanetArtwork.palette[color])
            planets[planet] = SKCircleRect(centerX: x, centerY: side * y, radius: radius)
        }
        return LevelNode(number: number, position: .zero, goalRectLocalSpace: cup,
                         startRectLocalSpace: start, localSpacePlanets: planets)
    }

    private typealias Challenge = (teeY: CGFloat, cupY: CGFloat,
                                   planets: [(x: CGFloat, y: CGFloat, radius: CGFloat, color: Int)])
    private static let challenges: [Challenge] = [
        (60, -70, [(-40, -82, 92, 0), (164, 206, 53, 3)]),
        (-108, 112, [(-99, 67, 68, 2), (112, -106, 83, 4)]),
        (132, -127, [(-88, -86, 70, 3), (129, 83, 75, 0)]),
        (-42, 62, [(8, 63, 101, 1), (-180, -216, 48, 2)]),
        (0, -123, [(-128, 78, 56, 4), (104, -177, 88, 3), (154, 140, 54, 2)]),
        (-131, -40, [(-76, -174, 84, 2), (111, 95, 76, 5)])
    ]
}
