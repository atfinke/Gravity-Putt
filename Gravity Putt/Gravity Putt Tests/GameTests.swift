//
//  GameTests.swift
//  GameTests
//
//  Created by Andrew Finke on 4/8/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import XCTest
import CloudKit
import SpriteKit
import StoreKit
#if os(iOS)
@testable import Gravity_Putt
import StoreKitTest
#endif

class GameTests: XCTestCase {

    func testPlanet() throws {
        let planet = Planet(radius: 12.5, color: .blue)
        let data = try JSONEncoder().encode(planet)

        let decoded = try JSONDecoder().decode(Planet.self, from: data)

        XCTAssertEqual(planet.radius, decoded.radius)
        XCTAssertEqual(planet.color, decoded.color)
    }

    func testRect() throws {
        let rect = SKCircleRect(center: CGPoint(x: 5, y: 12), radius: 20.5)
        let data = try JSONEncoder().encode(rect)

        let decoded = try JSONDecoder().decode(SKCircleRect.self, from: data)

        XCTAssertEqual(rect.radius, decoded.radius)
        XCTAssertEqual(rect.center, decoded.center)
    }

    func testLevel() throws {
        let level = LevelNode(size: CGSize(width: 1000, height: 800), number: 5)
        let data = try JSONEncoder().encode(level)

        let decoded = try JSONDecoder().decode(LevelNode.self, from: data)

        XCTAssertEqual(level.number, decoded.number)
        XCTAssertEqual(level.position, decoded.position)
        XCTAssertEqual(level.goalRectLocalSpace, decoded.goalRectLocalSpace)
        XCTAssertEqual(level.startRectLocalSpace, decoded.startRectLocalSpace)
        XCTAssertEqual(level.localSpacePlanets.count, decoded.localSpacePlanets.count)

        for levelPlanet in level.localSpacePlanets {
            var valid = false
            for decodedPlanet in decoded.localSpacePlanets {
                if levelPlanet.key.radius == decodedPlanet.key.radius && levelPlanet.key.position == decodedPlanet.key.position {
                    valid = true
                    break
                }
            }
            XCTAssertTrue(valid)
        }
    }

    func testLevels() throws {
        let levelOne = LevelNode(size: CGSize(width: 1000, height: 800), number: 5)
        let levelTwo = LevelNode(size: CGSize(width: 1000, height: 800), number: 15)
        let data = try JSONEncoder().encode([levelOne, levelTwo])

        let decoded = try JSONDecoder().decode([LevelNode].self, from: data)

        XCTAssertEqual(levelOne.number, decoded[0].number)
        XCTAssertEqual(levelOne.localSpacePlanets.count, decoded[0].localSpacePlanets.count)
        XCTAssertEqual(levelTwo.number, decoded[1].number)
        XCTAssertEqual(levelTwo.localSpacePlanets.count, decoded[1].localSpacePlanets.count)
    }

}

final class CourseTests: XCTestCase {
    private let suite = "GravityPuttTests.\(UUID().uuidString)"
    private lazy var defaults = UserDefaults(suiteName: suite)!
    private lazy var store = Store(defaults: defaults)

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testReviewRequestsUseCompletedHoleCheckpoint() {
        var requests = 0
        func complete(_ number: Int, _ strokes: Int, store: Store) {
            store.requestReviewIfDue(after: HoleStat(n: number, d: 0, s: strokes)) { requests += 1 }
        }

        complete(11, 1, store: store)
        complete(12, 2, store: store)
        XCTAssertEqual(requests, 0)
        complete(13, 1, store: store)
        XCTAssertEqual(requests, 1)
        let reopened = Store(defaults: defaults)
        complete(13, 1, store: reopened)
        complete(16, 2, store: reopened)
        complete(31, 2, store: reopened)
        XCTAssertEqual(requests, 1) // Free players never repeat.
        defaults.set(true, forKey: Store.identifier)
        complete(30, 1, store: reopened)
        XCTAssertEqual(requests, 1)
        complete(31, 2, store: reopened)
        complete(31, 2, store: reopened)
        complete(48, 1, store: reopened)
        XCTAssertEqual(requests, 2)
        complete(49, 2, store: reopened)
        XCTAssertEqual(requests, 3)
    }

    func testReviewFallbackAndReturningPlayers() {
        var requests = 0
        func complete(_ number: Int, _ strokes: Int) {
            store.requestReviewIfDue(after: HoleStat(n: number, d: 0, s: strokes)) { requests += 1 }
        }
        for number in 12...15 { complete(number, 2) }
        XCTAssertEqual(requests, 0)
        complete(16, 2)
        XCTAssertEqual(requests, 1)
        defaults.removeObject(forKey: "lastReviewRequestCompletedHole")
        defaults.set(true, forKey: Store.identifier)
        complete(42, 3)
        XCTAssertEqual(requests, 2)
        complete(42, 1)
        XCTAssertEqual(requests, 2)
    }

    private func game(_ saved: GameScene? = nil) -> GameScene {
        let scene = saved ?? GameScene()
        scene.store = store
        scene.updateViewport(viewSize: CGSize(width: 1000, height: 600),
                             safeArea: CGRect(x: 0, y: 0, width: 1000, height: 600))
        scene.setupScene()
        return scene
    }

    private func reload(_ scene: GameScene) throws -> GameScene {
        let data = try JSONEncoder().encode(scene)
        return game(try JSONDecoder().decode(GameScene.self, from: data))
    }

    private func finish(_ scene: GameScene, strokes: Int = 1) {
        for _ in 0..<strokes { scene.gameStats.hitShot(power: 30) }
        scene.moveToNextLevel(duration: 0)
    }

    private func tap(_ scene: GameScene, at point: CGPoint, releaseAt: CGPoint? = nil) {
        let offer = scene.unlockLevelsNode
        scene.inputDown(sceneLocation: .zero, cameraLocation: scene.cameraNode.convert(point, from: offer))
        scene.inputUp(sceneLocation: .zero, cameraLocation: scene.cameraNode.convert(releaseAt ?? point, from: offer))
    }

    func testTrailStaysBoundedAndFillsGapsOnSlowFrames() {
        let trail = ShotTrail()
        trail.start(at: .zero)
        trail.follow(CGPoint(x: 90, y: 0), tee: .zero)
        XCTAssertEqual(trail.children.map { $0.position.x }, [45, 60, 75, 90])
        for x in stride(from: 90, through: 9000, by: 30) {
            trail.follow(CGPoint(x: x, y: 0), tee: .zero)
        }
        XCTAssertEqual(trail.children.count, ShotTrail.capacity)
        let last = trail.children.map { $0.position.x }.sorted()
        XCTAssertEqual(last.last, 9000)
        XCTAssertEqual(last[1] - last[0], Design.playerPathSpacing)
        trail.finish()
        trail.start(at: CGPoint(x: 400, y: 100))
        trail.follow(CGPoint(x: 430, y: 100), tee: .zero)
        XCTAssertEqual(trail.children.filter { !$0.isHidden }.map { $0.position.x }, [415, 430])
    }

    func testOfferOnlyTrailsTheMovingBall() {
        let offer = UnlockLevelsNode()
        let screen = CGRect(x: 0, y: 0, width: 844, height: 390)
        offer.layout(size: screen.size, safeArea: screen)
        let finish = CGPoint(x: 150, y: 85)
        let tee = CGPoint(x: -160, y: 70)
        let dots = offer.children.compactMap { $0 as? SKSpriteNode }
        func checkWake() {
            let visible = dots.filter { !$0.isHidden && $0.alpha > 0 }
            XCTAssertFalse(visible.isEmpty)
            XCTAssertTrue(visible.allSatisfy { $0.position.x > offer.ball.position.x })
        }

        offer.animateEntry(at: 0.83, from: finish)
        checkWake()
        offer.animateEntry(at: CGFloat(UnlockLevelsNode.entryDuration), from: finish)
        XCTAssertEqual(offer.ball.position, offer.target.position)
        XCTAssertTrue(dots.allSatisfy { $0.isHidden })
        XCTAssertEqual(offer.controls.alpha, 1)
        offer.animateExit(at: 0.45, tee: tee)
        checkWake()
        offer.animateExit(at: CGFloat(UnlockLevelsNode.exitDuration), tee: tee)
        XCTAssertEqual(offer.ball.position, tee)
        XCTAssertTrue(dots.allSatisfy { $0.isHidden })
    }

    func testEdgeBounceMustReturnToASurfaceBeforeItCanSettle() throws {
        let scene = game()
        let planet = Planet(radius: 45, color: .blue)
        let boundary = (Design.maximumZoom - 0.2) * scene.levelSize.width / 2
        let radius = planet.radius + Design.playerRadius
        scene.planetNodesWorldSpace = [[planet: SKCircleRect(centerX: boundary, centerY: 0, radius: planet.radius)]]
        scene.didSimulatePhysics()
        scene.isPlayerReadyForHit = false
        let body = try XCTUnwrap(scene.player.physicsBody)
        body.fieldBitMask = SpriteCategory.player
        body.velocity = .zero

        // The far side of this planet is outside the course. Gravity stays active.
        scene.player.position = CGPoint(x: boundary + radius, y: 0)
        scene.didFinishUpdate()
        XCTAssertTrue(scene.isOffscreenResetQueued)
        XCTAssertTrue(scene.contactPlanet === planet)
        XCTAssertNil(scene.restingPosition)

        // At the apex of the bounce the contact callback may still name the planet.
        scene.player.position.x = boundary - radius - 3
        scene.didFinishUpdate()
        XCTAssertFalse(scene.isOffscreenResetQueued)
        XCTAssertNil(scene.contactPlanet)
        XCTAssertNil(scene.restingPosition)

        scene.player.position.x = boundary - radius
        scene.didFinishUpdate()
        XCTAssertEqual(scene.restingPosition, scene.player.position)
        XCTAssertTrue(scene.canPlay)
    }

    func testSavedLandingNearEdgeRemainsVisible() {
        let scene = GameScene()
        scene.restingPosition = CGPoint(x: 647, y: 478)
        _ = game(scene)
        for size in [CGSize(width: 844, height: 390), CGSize(width: 1000, height: 800)] {
            scene.updateViewport(viewSize: size, safeArea: CGRect(origin: .zero, size: size))
            let ball = scene.cameraNode.convert(scene.player.position, from: scene)
            XCTAssertLessThan(abs(ball.x) + Design.playerRadius, scene.size.width / 2)
            XCTAssertLessThan(abs(ball.y) + Design.playerRadius, scene.size.height / 2)
            XCTAssertLessThanOrEqual(scene.cameraNode.xScale, Design.maximumZoom + 0.001)
        }
    }

    func testSkyRouteVariesWithoutRepeatsOrReversals() {
        var openings = Set<[SkyRoute.Hue]>()
        for sample in UInt32(0)..<32 {
            let seed = sample * 123_456_789
            var route = SkyRoute(seed: seed)
            XCTAssertEqual(route.from, .indigo)
            var recent = [SkyRoute.Hue]()
            for _ in 0..<32 {
                XCTAssertFalse(recent.suffix(2).contains(route.from))
                recent.append(route.from)
                if recent.count == 4 { openings.insert(recent) }
                if recent.count % 4 == 0 {
                    XCTAssertEqual(Set(recent.suffix(4)).count, 4)
                }
                for count in 3...4 where recent.count >= 2 * count {
                    XCTAssertNotEqual(recent.suffix(count), recent.dropLast(count).suffix(count))
                }
                XCTAssertTrue((6...9).contains(route.length))
                let end = route.start + route.length
                let destination = route.to
                XCTAssertEqual(route.fraction(at: end), 1)
                route.seek(to: end)
                XCTAssertEqual(route.from, destination)
                XCTAssertEqual(route.fraction(at: end), 0)
            }
            var restored = SkyRoute(seed: seed)
            restored.seek(to: route.start + 1)
            XCTAssertEqual(restored, route)
        }
        XCTAssertEqual(openings.count, 6)
    }

    func testSavedCourseRestoresSkyDuringAGlide() throws {
        let scene = game()
        for _ in 1..<12 { finish(scene) }
        scene.gameStats.hitShot(power: 30)
        scene.moveToNextLevel(duration: Design.levelTransitionDuration)
        var destination = scene.courseSky.route
        destination.seek(to: scene.gameStats.holeNumber)
        let restored = try reload(scene)
        XCTAssertEqual(restored.courseSky.route, destination)
        XCTAssertEqual(restored.gameStats.holeNumber, 13)
    }

    func testSkyCoversZoomAndCameraTravelInBothDirections() {
        let scene = game()
        for size in [CGSize(width: 956, height: 440), CGSize(width: 1376, height: 1032)] {
            scene.updateViewport(viewSize: size, safeArea: CGRect(origin: .zero, size: size))
            let tileCounts = scene.starDepthNodes.map { $0.children.count }
            let screen = CGRect(x: -scene.size.width / 2, y: -scene.size.height / 2,
                                width: scene.size.width, height: scene.size.height)
            for layer in scene.courseSky.children { XCTAssertTrue(layer.frame.contains(screen)) }
            for i in [-1000, -1, 0, 1, 1000] {
                let center = CGPoint(x: 735 * i, y: -413 * i)
                scene.cameraNode.position = center
                for zoom in [1, 1.305, Design.maximumZoom, 1] {
                    scene.cameraNode.setScale(zoom)
                    scene.updateDepthNodes()
                    let span = scene.size.scaleComponents(by: zoom)
                    let visible = CGRect(x: center.x - span.width / 2, y: center.y - span.height / 2,
                                         width: span.width, height: span.height)
                    for (plane, parallax) in zip(scene.starDepthNodes, [CGFloat(0.10), 0.27, 0.48]) {
                        let bounds = plane.calculateAccumulatedFrame().insetBy(dx: -0.5, dy: -0.5)
                        XCTAssertTrue(bounds.contains(visible))
                        XCTAssertEqual(plane.xScale / zoom, 1 - parallax * (1 - 1 / zoom), accuracy: 0.0001)
                    }
                    XCTAssertEqual(scene.starDepthNodes.map { $0.children.count }, tileCounts)
                }
            }
        }
    }

    func testImmediateFirstShotAndTapDoesNotShoot() {
        let scene = game()
        XCTAssertTrue(scene.canPlay)
        XCTAssertFalse(scene.levels[0].localSpacePlanets.isEmpty)
        scene.inputDown(sceneLocation: .zero, cameraLocation: .zero)
        XCTAssertEqual(scene.aimAssist.position, scene.player.position)
        scene.inputUp(sceneLocation: .zero, cameraLocation: CGPoint(x: -3, y: 0))
        XCTAssertEqual(scene.gameStats.holeStrokes, 0)
        scene.inputDown(sceneLocation: .zero, cameraLocation: .zero)
        scene.inputUp(sceneLocation: CGPoint(x: -140, y: 0), cameraLocation: .zero)
        XCTAssertEqual(scene.gameStats.holeStrokes, 1)
        XCTAssertFalse(scene.canPlay)
        scene.inputDown(sceneLocation: .zero, cameraLocation: .zero)
        scene.inputUp(sceneLocation: CGPoint(x: -140, y: 0), cameraLocation: .zero)
        XCTAssertEqual(scene.gameStats.holeStrokes, 1)
    }

    func testOriginalCornerScoreAndLeaderboard() {
        final class LeaderboardScene: GameScene {
            var opens = 0
            override func showLeaderboard() { opens += 1 }
        }
        let scene = LeaderboardScene()
        _ = game(scene)
        let screen = CGRect(x: 0, y: 0, width: 568, height: 320)
        scene.updateViewport(viewSize: screen.size, safeArea: screen)
        XCTAssertTrue(scene.scoreNode.isHidden)
        finish(scene)
        XCTAssertTrue(scene.scoreNode.isHidden)
        finish(scene, strokes: 2)
        XCTAssertFalse(scene.scoreNode.isHidden)
        XCTAssertLessThan(scene.scoreNode.position.x, 0)
        XCTAssertLessThan(scene.scoreNode.position.y, 0)
        let labels = scene.scoreNode.children.compactMap { ($0 as? SKLabelNode)?.attributedText?.string }
        XCTAssertEqual(labels, ["3", "+0"])
        scene.inputDown(sceneLocation: .zero, cameraLocation: scene.scoreNode.position)
        XCTAssertEqual(scene.opens, 1)
        XCTAssertFalse(scene.isTargetingInput)
        for _ in 3...18 {
            let level = scene.levels[0]
            let tee = level.startRectLocalSpace
            let bottom = CGPoint(x: tee.center.x, y: tee.center.y - tee.radius)
            let point = scene.cameraNode.convert(bottom, from: level)
            XCTAssertGreaterThan(point.y, scene.scoreNode.calculateAccumulatedFrame().maxY)
            finish(scene)
        }
        let offer = scene.unlockLevelsNode
        let dialog = offer.controls.calculateAccumulatedFrame()
        XCTAssertTrue(screen.offsetBy(dx: -screen.midX, dy: -screen.midY).contains(dialog))
        XCTAssertEqual(offer.ball.position, offer.target.position)
        XCTAssertFalse(offer.target.children.contains { ($0 as? Goal)?.gravityField.parent != nil })
    }

    func testReloadOnAPlanetPreservesTheNextPutt() throws {
        let scene = game()
        let rect = try XCTUnwrap(scene.planetNodesWorldSpace.first?.values.first)
        let position = rect.center + CGPoint(x: 0, y: rect.radius + Design.playerRadius)
        scene.gameStats.hitShot(power: 25)
        scene.restingPosition = position
        let restored = try reload(scene)
        XCTAssertEqual(restored.player.position, position)
        let planet = try XCTUnwrap(restored.contactPlanet)
        XCTAssertTrue(planet.gravityField.isExclusive)
        restored.inputDown(sceneLocation: .zero, cameraLocation: .zero)
        restored.inputUp(sceneLocation: CGPoint(x: -150, y: 0), cameraLocation: .zero)
        XCTAssertEqual(restored.gameStats.holeStrokes, 2)
        XCTAssertNil(restored.contactPlanet)
        XCTAssertFalse(planet.gravityField.isExclusive)
        XCTAssertLessThan(planet.gravityField.strength, Design.planetFieldStrength)
        restored.moveToNextLevel(duration: 0)
        XCTAssertNil(restored.restingPosition)
    }

    func testEighteenFreeHolesThenUnlockOnSameCourse() throws {
        var scene = game()
        for number in 1...18 {
            XCTAssertEqual(scene.gameStats.holeNumber, number)
            XCTAssertEqual(scene.levels.map(\.number), [number, number + 1])
            XCTAssertNil(scene.unlockLevelsNode.parent)
            XCTAssertTrue(scene.canPlay)
            XCTAssertEqual(scene.takePlayableHoleArrival(), number)
            XCTAssertNil(scene.takePlayableHoleArrival())
            finish(scene, strokes: number.isMultiple(of: 2) ? 2 : 1)
            if number == 9 { scene = try reload(scene) }
        }
        XCTAssertEqual(scene.gameStats.holeStats.map(\.number), Array(1...18))
        XCTAssertEqual(scene.gameStats.aces, 9)
        XCTAssertEqual(scene.gameStats.completedHolesStrokes, 27)
        XCTAssertEqual(scene.gameStats.holeStrokes, 0)
        XCTAssertTrue(scene.needsUnlock)
        XCTAssertNotNil(scene.unlockLevelsNode.parent)
        XCTAssertFalse(scene.didShowPrice)
        let next = scene.levels[0].goalRectLocalSpace
        scene = try reload(scene)
        XCTAssertEqual(scene.gameStats.holeNumber, 19)
        XCTAssertEqual(scene.levels[0].goalRectLocalSpace, next)
        XCTAssertNotNil(scene.unlockLevelsNode.parent)
        XCTAssertFalse(scene.canPlay)
        XCTAssertNil(scene.takePlayableHoleArrival())
        XCTAssertTrue(store.handle(.purchased, productID: Store.identifier))
        XCTAssertNil(scene.unlockLevelsNode.parent)
        XCTAssertTrue(scene.canPlay)
        XCTAssertEqual(scene.takePlayableHoleArrival(), 19)
        XCTAssertNil(scene.takePlayableHoleArrival())
        XCTAssertEqual(scene.gameStats.completedHolesStrokes, 27)
        finish(scene)
        XCTAssertEqual(scene.gameStats.holeNumber, 20)
        XCTAssertEqual(scene.gameStats.aces, 10)
        XCTAssertTrue(store.handle(.failed, productID: Store.identifier))
        XCTAssertTrue(Store(defaults: defaults).hasUnlimited)
        let restored = try reload(scene)
        XCTAssertTrue(restored.canPlay)
        XCTAssertEqual(restored.gameStats, scene.gameStats)
        XCTAssertEqual(restored.levels.map(\.number), [20, 21])
    }

    private func checkpoint() -> GameScene {
        let scene = game()
        for _ in 1...18 { finish(scene, strokes: 2) }
        return scene
    }

    private func pull(_ scene: GameScene, distance: CGFloat = 155) {
        let origin = scene.cameraNode.position
        scene.inputDown(sceneLocation: origin, cameraLocation: .zero)
        scene.inputUp(sceneLocation: origin + CGPoint(x: -distance, y: 0),
                      cameraLocation: CGPoint(x: -distance, y: 0))
    }

    func testPreviewAndBackKeepTheFreeShot() throws {
        let scene = checkpoint()
        let offer = scene.unlockLevelsNode
        XCTAssertEqual(offer.action(at: offer.playPoint), .play)
        XCTAssertEqual(offer.action(at: offer.restorePoint), .restore)
        tap(scene, at: offer.playPoint, releaseAt: offer.buyPoint)
        XCTAssertTrue(scene.needsUnlock)
        tap(scene, at: offer.playPoint)
        XCTAssertTrue(scene.canPlay)
        XCTAssertFalse(scene.hint.isHidden)
        XCTAssertFalse(scene.backLabel.isHidden)
        pull(scene, distance: 1)
        XCTAssertNil(scene.round.putt)
        let point = scene.backLabel.position
        scene.inputDown(sceneLocation: .zero, cameraLocation: point)
        scene.inputUp(sceneLocation: .zero, cameraLocation: point)
        XCTAssertTrue(scene.needsUnlock)
        XCTAssertEqual(offer.action(at: offer.playPoint), .play)
        XCTAssertTrue(try reload(scene).round.canTry(scene.gameStats))
    }

    func testNumberedAceStartsEachNewFreeRound() throws {
        var scene = checkpoint()
        for hole in [19, 37, 55] {
            XCTAssertEqual(scene.levels.first?.number, hole)
            XCTAssertEqual(scene.gameStats.holeNumber, hole)
            XCTAssertTrue(scene.needsUnlock)
            tap(scene, at: scene.unlockLevelsNode.playPoint)
            pull(scene)
            let shot = try XCTUnwrap(scene.round.putt)
            XCTAssertTrue(shot.isChallenge)
            XCTAssertFalse(scene.canPlay)
            scene = try reload(scene)
            XCTAssertEqual(scene.round.putt, shot)
            XCTAssertEqual(scene.gameStats.holeStrokes, 1)
            scene.moveToNextLevel(duration: 0)
            XCTAssertNil(scene.round.putt)
            XCTAssertEqual(scene.round.freeThrough, hole + 17)
            XCTAssertEqual(scene.gameStats.holeNumber, hole + 1)
            XCTAssertEqual(scene.gameStats.holeStats.last?.strokes, 1)
            XCTAssertFalse(store.hasUnlimited)
            scene = try reload(scene)
            for _ in 1...17 {
                XCTAssertTrue(scene.canPlay)
                finish(scene, strokes: 2)
            }
            XCTAssertTrue(scene.needsUnlock)
            XCTAssertTrue(scene.round.canTry(scene.gameStats))
        }
    }

    func testMissPersistsThroughRelaunchAndPurchaseStartsFromSameLie() throws {
        var scene = checkpoint()
        let cup = scene.levels[0].goalRectLocalSpace
        tap(scene, at: scene.unlockLevelsNode.playPoint)
        pull(scene)
        let planet = try XCTUnwrap(scene.levels[0].localSpacePlanets.values.first)
        let lie = scene.levels[0].position + planet.center + CGPoint(x: 0, y: planet.radius + Design.playerRadius)
        scene.restingPosition = lie
        scene.resetPlayerPosition(to: lie)
        scene.finishMiss()
        scene = try reload(scene)
        XCTAssertTrue(scene.needsUnlock)
        XCTAssertEqual(scene.gameStats.holeStrokes, 1)
        XCTAssertFalse(scene.round.canTry(scene.gameStats))
        XCTAssertNil(scene.unlockLevelsNode.action(at: scene.unlockLevelsNode.playPoint))
        scene.playForItSelected()
        pull(scene)
        XCTAssertTrue(scene.needsUnlock)
        XCTAssertTrue(store.handle(.purchased, productID: Store.identifier))
        XCTAssertEqual(scene.levels[0].goalRectLocalSpace, cup)
        XCTAssertEqual(scene.player.position, lie)
        XCTAssertNotNil(scene.contactPlanet)
        XCTAssertTrue(scene.canPlay)
        pull(scene)
        XCTAssertEqual(scene.gameStats.holeStrokes, 2)
        XCTAssertFalse(try XCTUnwrap(scene.round.putt).isChallenge)
        scene.moveToNextLevel(duration: 0)
        XCTAssertEqual(scene.round.freeThrough, 18)
        XCTAssertEqual(scene.gameStats.holeStats.last?.strokes, 2)
    }

    func testOrdinaryPaidShotRestoredOnLockedDeviceShowsTheOffer() throws {
        let scene = checkpoint()
        XCTAssertTrue(store.handle(.restored, productID: Store.identifier))
        pull(scene)
        let shot = try XCTUnwrap(scene.round.putt)
        XCTAssertFalse(shot.isChallenge)
        defaults.removeObject(forKey: Store.identifier)
        let locked = try reload(scene)
        XCTAssertTrue(locked.needsUnlock)
        XCTAssertNotNil(locked.unlockLevelsNode.parent)
        XCTAssertFalse(locked.round.canTry(locked.gameStats))
        XCTAssertTrue(store.handle(.restored, productID: Store.identifier))
        XCTAssertNil(locked.unlockLevelsNode.parent)
        XCTAssertEqual(locked.round.putt, shot)
        XCTAssertFalse(locked.isPlayerReadyForHit)
        XCTAssertEqual(locked.gameStats.holeStrokes, 1)
    }

    func testArchivesKeepOneStrokeAndOneCourseAcrossConflicts() throws {
        let a = checkpoint()
        let b = try reload(a)
        let tee = try CourseArchive(scene: a)
        XCTAssertEqual(try CourseArchive(data: tee.data).position, tee.position)
        tap(a, at: a.unlockLevelsNode.playPoint)
        tap(b, at: b.unlockLevelsNode.playPoint)
        pull(a)
        pull(b, distance: 110)
        let first = try CourseArchive(scene: a)
        let competing = try CourseArchive(scene: b)
        XCTAssertEqual(first.position.compare(with: tee.position), .local)
        XCTAssertEqual(competing.position.compare(with: first.position), .remote)
        a.resetPlayerPosition()
        a.finishMiss()
        let missed = try CourseArchive(scene: a)
        XCTAssertEqual(missed.position.compare(with: first.position), .local)
        XCTAssertEqual(competing.position.compare(with: missed.position), .remote)
        XCTAssertEqual(try CourseArchive(scene: reload(a)).position, missed.position)

        let c = game()
        let d = try reload(c)
        finish(c)
        finish(d, strokes: 2)
        let local = try CourseArchive(scene: d)
        let remote = try CourseArchive(scene: c)
        XCTAssertEqual(local.position.compare(with: remote.position), .remote)
    }

    func testLegacyCourseConvertsOnlyTheUnplayedNextHole() throws {
        struct Legacy: Encodable {
            let gameStats: GameStats
            let levels: [LevelNode]
            let skySeed: UInt32 = 0
        }

        let old = LevelNode(size: Design.courseSize, number: 19)
        let previous = LevelNode(size: Design.courseSize, number: 18)
        old.position = previous.goalRectLocalSpace.center - old.startRectLocalSpace.center
        let newTee = previous.goalRectLocalSpace.center
        let stats = GameStats(holeStats: (1...17).map { HoleStat(n: $0, d: 0, s: 2) })
        let legacy = Legacy(gameStats: stats, levels: [previous, old])
        let saved = try JSONEncoder().encode(legacy)
        let updated = game(try JSONDecoder().decode(GameScene.self, from: saved))
        XCTAssertEqual(updated.levels[0].goalRectLocalSpace, previous.goalRectLocalSpace)
        XCTAssertEqual(updated.levels[1].goalRectLocalSpace, LevelNode.courseHole(number: 19, seed: 0).goalRectLocalSpace)
        finish(updated)
        // SpriteKit rounds node transforms to float precision on device.
        XCTAssertLessThan(updated.player.position.distance(to: newTee), 0.001)
        XCTAssertTrue(updated.needsUnlock)

        stats.hitShot(power: 20)
        stats.completedHole()
        stats.hitShot(power: 15)
        let played = try JSONEncoder().encode(Legacy(gameStats: stats, levels: [old]))
        let existing = game(try JSONDecoder().decode(GameScene.self, from: played))
        XCTAssertEqual(existing.levels[0].goalRectLocalSpace, old.goalRectLocalSpace)
        XCTAssertFalse(existing.round.canTry(existing.gameStats))
    }

    func testRewardClearsLowDestinationCupAndScore() {
        let scene = GameScene()
        scene.gameStats = GameStats(holeStats: (1...19).map { HoleStat(n: $0, d: 0, s: 2) })
        scene.round.freeThrough = 36
        let cup = SKCircleRect(center: CGPoint(x: 210, y: -300), radius: Design.goalRadius)
        let tee = SKCircleRect(center: CGPoint(x: -330, y: 32), radius: Design.goalRadius)
        scene.levels = [LevelNode(number: 20, position: .zero, goalRectLocalSpace: cup,
                                  startRectLocalSpace: tee, localSpacePlanets: [:])]
        _ = game(scene)
        scene.updateViewport(viewSize: CGSize(width: 844, height: 390),
                             safeArea: CGRect(x: 47, y: 0, width: 750, height: 370))
        scene.celebrateRound()
        XCTAssertLessThan(scene.hint.frame.maxX, cup.center.x - cup.radius)
        XCTAssertGreaterThan(scene.hint.frame.minX, scene.scoreNode.calculateAccumulatedFrame().maxX)
    }

    func testOfferReturnsToANearVerticalLieWithoutDoublingBack() {
        let offer = UnlockLevelsNode()
        let screen = CGRect(x: 0, y: 0, width: 844, height: 390)
        offer.layout(size: screen.size, safeArea: screen)
        let lie = offer.target.position + CGPoint(x: 37, y: -112)
        var lastY = offer.target.position.y
        for frame in 0...68 {
            offer.animateExit(at: CGFloat(frame) / 60, tee: lie)
            XCTAssertLessThanOrEqual(offer.ball.position.y, lastY + 0.001)
            lastY = offer.ball.position.y
        }
        XCTAssertEqual(offer.ball.position, lie)
    }

    func testChallengeLaunchesAndCommitsBeforeSignedOutCloudReply() throws {
        final class Database: CourseDatabase {
            var fetchReply: Reply?
            var fetches = 0
            func fetch(_ reply: @escaping Reply) { fetches += 1; fetchReply = reply }
            func save(_ value: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply) {
                XCTFail("Signed-out device should not upload")
            }
        }
        let scene = checkpoint()
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { SaveUtility.finishPendingWrites(); try? FileManager.default.removeItem(at: path) }
        let disk = SaveUtility(directory: path, defaults: defaults)
        let database = Database()
        scene.cloudSave = CloudSave(disk: disk, database: database)
        scene.save()
        XCTAssertNil(scene.takePlayableHoleArrival())
        tap(scene, at: scene.unlockLevelsNode.playPoint)
        XCTAssertTrue(scene.canPlay)
        XCTAssertEqual(scene.takePlayableHoleArrival(), 19)
        XCTAssertNil(scene.takePlayableHoleArrival())
        pull(scene)
        let shot = try XCTUnwrap(scene.round.putt)
        XCTAssertFalse(scene.isPlayerReadyForHit)
        XCTAssertEqual(disk.read()?.round.putt, shot)
        XCTAssertEqual(disk.read()?.gameStats.holeStrokes, 1)
        database.fetchReply?(.failure(CKError(.notAuthenticated)))
        let finished = expectation(description: "signed-out reply handled")
        DispatchQueue.main.async { finished.fulfill() }
        wait(for: [finished], timeout: 2)
        XCTAssertEqual(scene.round.putt, shot)
        XCTAssertFalse(scene.isPlayerReadyForHit)
        XCTAssertEqual(database.fetches, 1)
        let resumed = game(try XCTUnwrap(disk.read()))
        XCTAssertEqual(resumed.round.putt, shot)
        XCTAssertEqual(resumed.gameStats.holeStrokes, 1)
        XCTAssertFalse(resumed.isPlayerReadyForHit)
        scene.finishMiss()
        XCTAssertNil(disk.read()?.round.putt)
        XCTAssertEqual(disk.read()?.gameStats.holeStrokes, 1)
        XCTAssertEqual(database.fetches, 1)
    }

    func testFailedLocalChallengeCommitLeavesSameUnspentShot() throws {
        final class Database: CourseDatabase {
            func fetch(_ reply: @escaping Reply) { XCTFail("Failed disk commit must not sync") }
            func save(_ value: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply) {
                XCTFail("Failed disk commit must not upload")
            }
        }
        let scene = checkpoint()
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try Data().write(to: path)
        defer { try? FileManager.default.removeItem(at: path) }
        scene.cloudSave = CloudSave(disk: SaveUtility(directory: path, defaults: defaults), database: Database())
        tap(scene, at: scene.unlockLevelsNode.playPoint)
        let lie = scene.player.position
        pull(scene)
        XCTAssertNil(scene.round.putt)
        XCTAssertEqual(scene.gameStats.holeStrokes, 0)
        XCTAssertEqual(scene.player.position, lie)
        XCTAssertTrue(scene.canPlay)
        XCTAssertTrue(scene.round.canTry(scene.gameStats))
    }

    func testCloudConflictWaitsForLocalShotThenKeepsOneWholeWinner() throws {
        final class Database: CourseDatabase {
            var saved: CourseArchive?
            let winner: CourseArchive
            var firstWrite: (() -> Void)?
            init(winner: CourseArchive) { self.winner = winner }
            func fetch(_ reply: @escaping Reply) {
                reply(.success(CloudCourse(owner: "same-player", record: CKRecord(recordType: "PuttCourse"), archive: saved)))
            }
            func save(_ value: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply) {
                XCTAssertNotEqual(value.position.putt, nil)
                saved = winner
                firstWrite?()
                firstWrite = nil
                reply(.failure(CKError(.serverRecordChanged)))
            }
        }
        let first = checkpoint()
        let second = try reload(first)
        tap(first, at: first.unlockLevelsNode.playPoint)
        pull(first)
        first.resetPlayerPosition()
        first.finishMiss()
        let winner = try CourseArchive(scene: first)
        let database = Database(winner: winner)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { SaveUtility.finishPendingWrites(); try? FileManager.default.removeItem(at: path) }
        let disk = SaveUtility(directory: path, defaults: defaults)
        try disk.select(owner: "same-player", data: CourseArchive(scene: second).data)
        second.cloudSave = CloudSave(disk: disk, database: database)
        let conflicted = expectation(description: "first server write wins")
        database.firstWrite = { conflicted.fulfill() }
        var installed = false
        let replaced = expectation(description: "settled local shot reconciled")
        second.replaceScene = { next in
            installed = true
            XCTAssertEqual(try? CourseArchive(scene: next).position, winner.position)
            XCTAssertEqual(next.round.freeThrough, first.round.freeThrough)
            replaced.fulfill()
        }
        tap(second, at: second.unlockLevelsNode.playPoint)
        pull(second, distance: 120)
        XCTAssertFalse(second.isPlayerReadyForHit)
        wait(for: [conflicted], timeout: 3)
        XCTAssertFalse(installed)
        XCTAssertEqual(disk.read()?.round.putt, second.round.putt)
        second.resetPlayerPosition()
        second.finishMiss()
        wait(for: [replaced], timeout: 3)
        XCTAssertEqual(try CourseArchive(scene: XCTUnwrap(disk.read())).position, winner.position)
    }

    func testAccountSelectionPreservesLegacyAndUnrelatedSlots() throws {
        final class Database: CourseDatabase {
            let other: CourseArchive
            init(other: CourseArchive) { self.other = other }
            func fetch(_ reply: @escaping Reply) {
                reply(.success(CloudCourse(owner: "other", record: CKRecord(recordType: "PuttCourse"), archive: other)))
            }
            func save(_ value: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply) {
                XCTFail("Do not upload the previous player's course")
            }
        }
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { SaveUtility.finishPendingWrites(); try? FileManager.default.removeItem(at: path) }
        let disk = SaveUtility(directory: path, defaults: defaults)
        let legacy = try CourseArchive(scene: game())
        try disk.write(legacy.data, immediately: true)
        let guest = try CourseArchive(scene: checkpoint())
        try disk.select(owner: "signed-out", data: guest.data)
        let scene = checkpoint()
        let former = try CourseArchive(scene: scene)
        try disk.select(owner: "former", data: former.data)
        let otherScene = game()
        finish(otherScene, strokes: 2)
        let other = try CourseArchive(scene: otherScene)
        let replaced = expectation(description: "install only the new account")
        scene.cloudSave = CloudSave(disk: disk, database: Database(other: other))
        scene.replaceScene = { next in
            XCTAssertEqual(try? CourseArchive(scene: next).position, other.position)
            replaced.fulfill()
        }
        scene.save(immediately: true)
        wait(for: [replaced], timeout: 3)
        XCTAssertEqual(disk.owner, "other")
        XCTAssertEqual(try CourseArchive(scene: XCTUnwrap(disk.read(owner: "former"))).position, former.position)
        XCTAssertEqual(try CourseArchive(scene: XCTUnwrap(disk.read(owner: "signed-out"))).position, guest.position)
        XCTAssertEqual(try CourseArchive(scene: XCTUnwrap(disk.read(owner: nil))).position, legacy.position)
    }

    #if DEBUG && os(iOS) && !targetEnvironment(simulator)
    @MainActor
    func testIsolatedDevelopmentCloudRoundTrip() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GRAVITY_PUTT_DEVELOPMENT_CLOUD_QA"] == "1",
                          "Requires an explicitly verified Development-signed test host")
        XCTAssertTrue(Debugging.isRunningTests)
        let container = CKContainer(identifier: "iCloud.com.andrewfinke.space.golf")
        let status = try await container.accountStatus()
        try XCTSkipUnless(status == .available, "No iCloud account available")
        let name = "dot-qa-" + UUID().uuidString
        print("Gravity Putt Development QA record: \(name)")
        let id = CKRecord.ID(recordName: name)
        let database = PrivateCourseDatabase(recordName: name)
        func fetch() async throws -> CloudCourse {
            try await withCheckedThrowingContinuation { continuation in
                database.fetch { continuation.resume(with: $0) }
            }
        }
        func save(_ archive: CourseArchive, replacing course: CloudCourse) async throws -> CloudCourse {
            try await withCheckedThrowingContinuation { continuation in
                database.save(archive, replacing: course) { continuation.resume(with: $0) }
            }
        }
        func cleanup() async throws {
            do { _ = try await container.privateCloudDatabase.deleteRecord(withID: id) }
            catch let error as CKError where error.code == .unknownItem { }
            let deleted = try await fetch()
            XCTAssertNil(deleted.archive, "Only the synthetic record is deleted")
            print("Gravity Putt Development QA record cleanup verified: \(name)")
        }
        let empty = try await fetch()
        guard empty.archive == nil else {
            XCTFail("Synthetic record must not already exist")
            return
        }
        let scene = checkpoint()
        tap(scene, at: scene.unlockLevelsNode.playPoint)
        pull(scene)
        let shot = try XCTUnwrap(scene.round.putt)
        let inline = try CourseArchive(scene: scene)
        do {
            _ = try await save(inline, replacing: empty)
            let first = try await fetch()
            let readback = try XCTUnwrap(first.archive)
            XCTAssertEqual(readback.data, inline.data)
            let resumed = game(try JSONDecoder().decode(GameScene.self, from: readback.data))
            XCTAssertEqual(resumed.round.putt, shot)
            XCTAssertEqual(resumed.gameStats.holeStrokes, 1)
            // Valid trailing JSON whitespace exercises the asset path without
            // creating an imaginary enormous course or touching player data.
            var padded = inline.data
            padded.append(Data(repeating: 0x20, count: 750_001))
            let asset = try CourseArchive(data: padded)
            _ = try await save(asset, replacing: first)
            let second = try await fetch()
            XCTAssertEqual(second.archive?.data, asset.data)
            XCTAssertEqual(second.archive?.position, inline.position)
            do {
                _ = try await save(inline, replacing: first)
                XCTFail("A stale change tag must not overwrite the asset")
            } catch let error as CKError {
                XCTAssertEqual(error.code, .serverRecordChanged)
            }
            let unchanged = try await fetch()
            XCTAssertEqual(unchanged.archive?.data, asset.data)
            try await cleanup()
        } catch {
            try await cleanup()
            throw error
        }
    }
    #endif

    func testCancellationPendingAndFailedRestoreCannotBypassLimit() throws {
        let scene = game()
        for _ in 1...18 { finish(scene) }
        XCTAssertFalse(store.handle(.purchased, productID: "another.product"))
        XCTAssertFalse(store.handle(.deferred, productID: Store.identifier))
        XCTAssertEqual(store.state, .deferred)
        XCTAssertNil(scene.unlockLevelsNode.action(at: scene.unlockLevelsNode.restorePoint))
        XCTAssertTrue(store.handle(.failed, productID: Store.identifier, cancelled: true))
        XCTAssertEqual(store.state, .cancelled)
        XCTAssertTrue(store.handle(.failed, productID: Store.identifier))
        XCTAssertEqual(store.state, .failed)
        store.completeEmptyRestore()
        XCTAssertEqual(store.state, .noPurchases)
        store.failRestore(cancelled: false)
        XCTAssertEqual(store.state, .restoreFailed)
        store.failRestore(cancelled: true)
        XCTAssertEqual(store.state, .cancelled)
        XCTAssertFalse(store.hasUnlimited)
        XCTAssertEqual(scene.unlockLevelsNode.action(at: scene.unlockLevelsNode.buyPoint), .retry)
        XCTAssertEqual(scene.unlockLevelsNode.action(at: scene.unlockLevelsNode.restorePoint), .restore)
        scene.unlockLevelsNode.removeFromParent()
        XCTAssertFalse(scene.canPlay)
        scene.finishedTargeting(pullBackLocation: CGPoint(x: -160, y: 0))
        scene.moveToNextLevel(duration: 0)
        XCTAssertEqual(scene.gameStats.holeStats.count, 18)
        XCTAssertEqual(scene.gameStats.holeStrokes, 0)
        let restored = try reload(scene)
        XCTAssertNotNil(restored.unlockLevelsNode.parent)
        XCTAssertFalse(restored.canPlay)
        XCTAssertTrue(store.handle(.restored, productID: Store.identifier))
        XCTAssertNil(restored.unlockLevelsNode.parent)
        XCTAssertTrue(restored.canPlay)
    }

    func testOriginalSaveRetainsCourseLifetimeStatsAndExistingUnlock() throws {
        struct OriginalStats: Encodable {
            let holeStats = (1...41).map { HoleStat(n: $0, d: 5, s: 1) }
            let holeStrokes = 2
            let holeDuration = 8
            let fores = 3
        }
        struct OriginalSave: Encodable {
            let lastLevel = LevelNode(size: Design.courseSize, number: 41)
            let levels = [LevelNode(size: Design.courseSize, number: 42),
                          LevelNode(size: Design.courseSize, number: 43)]
            let gameStats = OriginalStats()
        }
        let old = OriginalSave()
        let data = try JSONEncoder().encode(old)
        defaults.set(true, forKey: "com.andrewfinke.space.golf.unlock.levels")
        XCTAssertTrue(Debugging.isRunningTests)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { SaveUtility.finishPendingWrites(); try? FileManager.default.removeItem(at: path) }
        let disk = SaveUtility(directory: path, defaults: defaults)
        try disk.write(data, immediately: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path.appendingPathComponent("scene_data").path))
        let scene = game(try XCTUnwrap(disk.read()))
        XCTAssertTrue(scene.canPlay)
        XCTAssertNil(scene.unlockLevelsNode.parent)
        XCTAssertEqual(scene.lastLevel?.number, 41)
        XCTAssertEqual(scene.levels[0].goalRectLocalSpace, old.levels[0].goalRectLocalSpace)
        XCTAssertEqual(scene.gameStats.holeNumber, 42)
        XCTAssertEqual(scene.gameStats.aces, 41)
        XCTAssertEqual(scene.gameStats.fores, 3)
        XCTAssertEqual(scene.gameStats.holeStrokes, 2)
        XCTAssertEqual(scene.gameStats.holeDuration, 8)
        try disk.write(CourseArchive(scene: scene).data, immediately: true)
        XCTAssertEqual(disk.read()?.gameStats, scene.gameStats)
        XCTAssertTrue(game(try XCTUnwrap(disk.read())).canPlay)
    }

    #if os(iOS) && targetEnvironment(simulator)
    private func startTestSession() throws -> SKTestSession {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "GravityPutt", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()
        addTeardownBlock { [weak store] in
            store?.onChange = nil
            session.clearTransactions()
            session.resetToDefaultState()
        }
        return session
    }

    private func localStore() throws -> SKTestSession {
        let session = try startTestSession()
        store.startObserving()
        let loaded = expectation(description: "StoreKit provided a price")
        store.onChange = { [weak store] in
            if store?.price != nil { loaded.fulfill() }
        }
        store.loadPrice()
        wait(for: [loaded], timeout: 12)
        XCTAssertEqual(try XCTUnwrap(store.price), "$0.99")
        return session
    }

    private func waitUntilDelivered() {
        let delivered = expectation(description: "StoreKit finished delivery")
        let task = Task { @MainActor in
            while !Task.isCancelled {
                var unfinished = false
                for await result in Transaction.unfinished {
                    if case .verified(let transaction) = result, transaction.productID == Store.identifier {
                        unfinished = true
                        break
                    }
                }
                if !unfinished {
                    delivered.fulfill()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        wait(for: [delivered], timeout: 5)
        task.cancel()
    }

    func testLocalStoreKitPurchaseAndRestore() throws {
        let session = try localStore()
        let scene = game()
        for _ in 1...18 { finish(scene, strokes: 2) }
        func waitForAccess(_ scene: GameScene) {
            let delivered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                scene.canPlay && scene.unlockLevelsNode.parent == nil
            }, object: nil)
            wait(for: [delivered], timeout: 12)
        }
        XCTAssertTrue(scene.didShowPrice)
        tap(scene, at: scene.unlockLevelsNode.buyPoint, releaseAt: scene.unlockLevelsNode.restorePoint)
        XCTAssertEqual(store.state, .idle)
        XCTAssertTrue(session.allTransactions().isEmpty)
        tap(scene, at: scene.unlockLevelsNode.buyPoint)
        XCTAssertEqual(store.state, .purchasing)
        tap(scene, at: scene.unlockLevelsNode.buyPoint)
        waitForAccess(scene)
        XCTAssertEqual(session.allTransactions().count, 1)
        waitUntilDelivered()

        // A fresh local install has no entitlement cache.
        defaults.removeObject(forKey: Store.identifier)
        let fresh = try reload(scene)
        XCTAssertFalse(fresh.canPlay)
        tap(fresh, at: fresh.unlockLevelsNode.restorePoint)
        waitForAccess(fresh)
        XCTAssertEqual(store.state, .idle)
        XCTAssertTrue(store.hasUnlimited)
        XCTAssertEqual(fresh.gameStats.holeNumber, 19)
        XCTAssertEqual(fresh.gameStats.completedHolesStrokes, 36)
        XCTAssertEqual(session.allTransactions().count, 1)
        fresh.inputDown(sceneLocation: .zero, cameraLocation: .zero)
        fresh.inputUp(sceneLocation: CGPoint(x: -160, y: 0), cameraLocation: .zero)
        XCTAssertEqual(fresh.gameStats.holeStrokes, 1)
    }

    func testLocalStoreKitAskToBuy() throws {
        let session = try localStore()
        session.askToBuyEnabled = true
        let scene = game()
        for _ in 1...18 { finish(scene) }
        let updateDialog = store.onChange
        let pending = expectation(description: "Waiting for approval")
        store.onChange = { [weak store] in
            updateDialog?()
            if store?.state == .deferred { pending.fulfill() }
        }
        store.purchase()
        wait(for: [pending], timeout: 8)
        XCTAssertFalse(store.hasUnlimited)
        XCTAssertFalse(scene.canPlay)
        store.purchase()
        XCTAssertEqual(session.allTransactions().count, 1)
        let transaction = try XCTUnwrap(session.allTransactions().first)
        let approved = expectation(description: "Parent approval delivered")
        store.onChange = { [weak store] in
            updateDialog?()
            if store?.hasUnlimited == true { approved.fulfill() }
        }
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        wait(for: [approved], timeout: 8)
        waitUntilDelivered()
        XCTAssertTrue(store.hasUnlimited)
        XCTAssertTrue(scene.canPlay)
        XCTAssertNil(scene.unlockLevelsNode.parent)
    }
    #endif
}
