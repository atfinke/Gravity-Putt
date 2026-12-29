//
//  StoreScreenshotScene.swift
//  Gravity Putt iOS
//

#if DEBUG && targetEnvironment(simulator)
import SpriteKit

/// Fastlane uses the real controls and flight physics, without touching a player's save.
final class StoreScreenshotScene: GameScene {
    enum Shot: String { case curve, aim, landing, first }
    private var shot = Shot.first

    static func make() -> StoreScreenshotScene? {
        guard UserDefaults.standard.bool(forKey: "FASTLANE_SNAPSHOT"),
              let name = UserDefaults.standard.string(forKey: "PUTT_SCREENSHOT"),
              let shot = Shot(rawValue: name) else { return nil }
        let scene = StoreScreenshotScene()
        scene.shot = shot
        return scene
    }

    override func save() {}

    override func didMove(to view: SKView) {
        // The screenshot scene does not start the store or Game Center.
        let previous = shot == .landing ? 9 : shot == .aim ? 5 : shot == .curve ? 2 : 0
        let scores = [1, 2, 1, 3, 2, 1, 1, 2, 2].prefix(previous)
        gameStats = GameStats(holeStats: scores.enumerated().map { HoleStat(n: $0.offset + 1, d: 0, s: $0.element) })

        let violet = PlanetArtwork.palette[0]
        let coral = PlanetArtwork.palette[1]
        let blue = PlanetArtwork.palette[2]
        let amber = PlanetArtwork.palette[3]
        switch shot {
        case .curve:
            stage(start: (-365, 130), goal: (295, -135),
                  planets: [(-44, -54, 86, violet), (53, 272, 50, coral), (-178, -263, 67, amber)])
        case .aim:
            stage(start: (-365, -145), goal: (288, 181),
                  planets: [(-114, -146, 75, blue), (48, 185, 67, coral), (-135, 70, 42, amber)])
        case .landing:
            stage(start: (-375, -115), goal: (305, -155),
                  planets: [(-205, 70, 112, violet), (85, -124, 80, amber), (203, 258, 58, blue)])
            restingPosition = CGPoint(x: -134.8, y: 163.6)
            gameStats.hitShot(power: 32)
        case .first:
            stage(start: (-345, 72), goal: (290, -12), planets: [(-30, -135, 84, violet)])
        }
        setupScene()
        switch shot {
        case .curve, .aim:
            run(.sequence([.wait(forDuration: 0.4), .run { [weak self] in
                guard let self = self else { return }
                let start = self.player.position
                self.setTargeting(startLocation: start)
                if self.shot == .curve {
                    self.finishedTargeting(pullBackLocation: start - CGPoint(x: 139, y: 0))
                } else {
                    self.setTargeting(pullBackLocation: start - CGPoint(x: 154, y: 125))
                }
            }]))
        case .landing:
            let start = player.position
            setTargeting(startLocation: start)
            setTargeting(pullBackLocation: start - CGPoint(x: 144, y: -82))
        case .first:
            break
        }
        if shot == .first {
            run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in self?.ready() }]))
        }
    }

    private func stage(start: (CGFloat, CGFloat), goal: (CGFloat, CGFloat),
                       planets: [(CGFloat, CGFloat, CGFloat, SKColor)]) {
        var bodies = [Planet: SKCircleRect]()
        for (x, y, radius, color) in planets {
            let planet = Planet(radius: radius, color: color)
            bodies[planet] = SKCircleRect(centerX: x, centerY: y, radius: radius)
        }
        let level = LevelNode(number: gameStats.holeNumber, position: .zero,
                              goalRectLocalSpace: SKCircleRect(centerX: goal.0, centerY: goal.1, radius: Design.goalRadius),
                              startRectLocalSpace: SKCircleRect(centerX: start.0, centerY: start.1, radius: Design.goalRadius),
                              localSpacePlanets: bodies)
        let next = LevelNode(number: gameStats.holeNumber + 1,
                             position: level.goalRectLocalSpace.center + CGPoint(x: 370, y: 0),
                             goalRectLocalSpace: SKCircleRect(centerX: 300, centerY: 0, radius: Design.goalRadius),
                             startRectLocalSpace: SKCircleRect(centerX: -370, centerY: 0, radius: Design.goalRadius),
                             localSpacePlanets: [:])
        levels = [level, next]
    }

    override func didFinishUpdate() {
        super.didFinishUpdate()
        switch shot {
        case .curve:
            if player.position.x > 200 { ready() }
        case .aim, .landing:
            // On a slow simulator a fixed delay can freeze the arrow mid-fade.
            if aimAssist.alpha >= 0.999 { ready() }
        case .first:
            break
        }
    }

    private func ready() {
        isPaused = true
        view?.isAccessibilityElement = true
        view?.accessibilityIdentifier = "ready-\(shot.rawValue)"
    }
}
#endif
