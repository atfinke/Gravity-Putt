//
//  GameScene.swift
//  Gravity Putt Shared
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit
import StoreKit

class GameScene: SKScene, Codable {
    enum CodingKeys: String, CodingKey {
        case lastLevel, levels, gameStats, restingPosition, skySeed, round
    }

    let aimAssist = AimAssist()
    let cameraNode = SKCameraNode()
    let scoreNode = SKNode()
    let leaderboardButton = LeaderboardButton()
    private let strokesLabel = SKLabelNode()
    private let holeLabel = SKLabelNode()
    let hint = SKLabelNode()
    let backLabel = SKLabelNode()
    var pressedBack = false
    var round = RoundProgress()
    private var savedBeforeRounds = false
    var previewingShot = false
    var checkingShot = false
    var offerMessage: String?
    var cloudSave: CloudSave?
    var replaceScene: ((GameScene) -> Void)?
    let unlockLevelsNode = UnlockLevelsNode()

    let courseSky = CourseSky()
    var lastStarZoom: CGFloat = 1
    var starDepthNodes = [StarDepthNode]()
    var lastStarCenter = CGPoint.zero
    var contactPlanet: Planet? {
        didSet {
            oldValue?.gravityField.isExclusive = false
            contactPlanet?.gravityField.isExclusive = true
        }
    }

    // Player
    var isOffscreenResetQueued = false
    var impactPlanet: Planet?
    var isPlayerReadyForHit = true
    var playerNeedsPhysicsBodyDynamics = false
    var playerVelocityModifier: CGFloat = 1.0
    let player = Player(radius: Design.playerRadius)
    let trail = ShotTrail()

    let levelSize = Design.courseSize
    private var hasSetupScene = false
    var isTransitioning = false
    private var prepareOfferAtRest = false
    var offerViewport: (size: CGSize, safeArea: CGRect)?
    private var activeFrameRate = 60
    private var restingSince: TimeInterval?
    private var lastTick: TimeInterval = 0
    private var lastArrivedHole: Int?
    var previousFrame: TimeInterval?
    private var frameInterval: TimeInterval = 1.0 / 60
    var levels = [LevelNode]()
    var lastLevel: LevelNode?
    private weak var tee: Goal?
    var activeLevelGoalNode: Goal?
    var activeLevelGoalNodeWorldSpace: SKCircleRect?
    var planetNodesWorldSpace = [[Planet: SKCircleRect]]()

    private(set) var didShowPrice = false
    private var dragOrigin = CGPoint.zero
    var pressedAction: UnlockLevelsNode.Action?
    var isTargetingInput = false
    var restingPosition: CGPoint?

    // The purchase boundary also applies on relaunch and during StoreKit callbacks.
    var needsUnlock: Bool {
        !store.hasUnlimited && gameStats.holeNumber > round.freeThrough && !previewingShot
    }
    var canPlay: Bool {
        !isTransitioning && !checkingShot && isPlayerReadyForHit && !needsUnlock &&
            round.putt == nil && unlockLevelsNode.parent == nil
    }

    var gameStats = GameStats()
    let leaderboardUtility = LeaderboardUtility()
    let hapticsUtility = HapticsUtility()
    weak var presentingController: SKController?
    var store = Store.shared

    // MARK: - Initialization and saves

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFill
    }

    override convenience init() {
        self.init(size: Design.courseSize)
    }

    required convenience init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        gameStats = try values.decode(GameStats.self, forKey: .gameStats)
        if let saved = try values.decodeIfPresent(RoundProgress.self, forKey: .round) {
            round = saved
        } else {
            savedBeforeRounds = true
        }
        if let seed = try values.decodeIfPresent(UInt32.self, forKey: .skySeed) {
            courseSky.route = SkyRoute(seed: seed)
        }
        lastLevel = try values.decodeIfPresent(LevelNode.self, forKey: .lastLevel)
        levels = try values.decode([LevelNode].self, forKey: .levels)
        restingPosition = try values.decodeIfPresent(CGPoint.self, forKey: .restingPosition)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(gameStats, forKey: .gameStats)
        try container.encode(round, forKey: .round)
        try container.encode(courseSky.route.seed, forKey: .skySeed)
        try container.encodeIfPresent(lastLevel, forKey: .lastLevel)
        try container.encode(levels, forKey: .levels)
        try container.encodeIfPresent(restingPosition, forKey: .restingPosition)
    }

    @discardableResult
    func save(immediately: Bool = false) -> Bool {
        guard view != nil || cloudSave != nil else { return true }
        return SaveUtility.save(scene: self, immediately: immediately)
    }

    // MARK: - Setup

    func setupScene() {
        guard !hasSetupScene else { return }
        hasSetupScene = true
        if let view = view { activeFrameRate = view.preferredFramesPerSecond }
        cameraNode.zPosition = ZPosition.hud.rawValue
        addChild(cameraNode)
        camera = cameraNode
        cameraNode.addChild(scoreNode)
        scoreNode.addChild(leaderboardButton)
        for label in [strokesLabel, holeLabel] {
            label.horizontalAlignmentMode = .left
            label.verticalAlignmentMode = .center
            scoreNode.addChild(label)
        }
        strokesLabel.position.x = Design.leaderboardButtonSize / 2 + 10

        #if os(tvOS)
        let instruction = "Swipe back on the remote to putt."
        #else
        let instruction = "Drag left anywhere. Release to putt."
        #endif
        hint.attributedText = .stylized(string: instruction, size: 16, weight: .semibold, rounded: true)
        hint.alpha = 0.9
        hint.verticalAlignmentMode = .center
        cameraNode.addChild(hint)
        backLabel.attributedText = .stylized(string: "‹ Back", size: 17, weight: .semibold, rounded: true,
                                             outline: CourseSky.background)
        backLabel.verticalAlignmentMode = .center
        backLabel.isHidden = true
        cameraNode.addChild(backLabel)
        backgroundColor = CourseSky.background
        courseSky.zPosition = ZPosition.background.rawValue - cameraNode.zPosition
        courseSky.resize(to: size)
        cameraNode.addChild(courseSky)
        aimAssist.alpha = 0
        addChild(aimAssist)
        addChild(player)
        addChild(trail)
        physicsWorld.contactDelegate = self
        store.onChange = { [weak self] in self?.refreshUnlock() }

        if savedBeforeRounds { prepareSavedRound() }
        if let previous = lastLevel {
            previous.goalNode.removeFromParent()
            attach(previous)
        }
        for level in levels { attach(level) }
        if levels.isEmpty { addLevel() }
        tee = levels[0].addTee()
        if levels.count == 1 { addLevel() }
        activateLevel(duration: 0)
        createDepthNodes()
        if let putt = round.putt {
            resumeSavedPutt(putt)
        } else {
            save()
        }
    }

    func updateViewport(viewSize: CGSize, safeArea: CGRect) {
        guard let viewport = GameViewport(viewSize: viewSize, courseSize: levelSize) else { return }
        if size != viewport.sceneSize {
            size = viewport.sceneSize
            if isPlayerReadyForHit, let point = restingPosition {
                cameraNode.removeAction(forKey: "playerZoom")
                cameraNode.setScale(restingZoom(at: point))
            }
            courseSky.resize(to: size)
            resizeDepthNodes()
        }
        let unit = viewport.unitsPerPoint
        #if os(tvOS)
        let scale: CGFloat = 2
        #else
        let scale: CGFloat = 1
        #endif
        let bottom = size.height / 2 - safeArea.maxY * unit
        let centerX = safeArea.midX * unit - size.width / 2
        scoreNode.setScale(unit * scale)
        let inset = (Design.leaderboardButtonSize / 2 + 14) * scoreNode.xScale
        let leading = (Design.leaderboardButtonSize / 2 + 7) * scoreNode.xScale
        scoreNode.position = CGPoint(x: safeArea.minX * unit - size.width / 2 + leading, y: bottom + inset)
        hint.setScale(unit * scale)
        backLabel.setScale(unit * scale)
        backLabel.position = CGPoint(x: safeArea.minX * unit - size.width / 2 + 47 * unit,
                                     y: size.height / 2 - (safeArea.minY + 27) * unit)
        hint.position = CGPoint(x: centerX, y: bottom + inset)
        offerViewport = (viewSize, safeArea)
        unlockLevelsNode.setScale(unit)
        layoutHint()
        if unlockLevelsNode.parent != nil {
            layoutOffer()
        }
    }

    func updateScoreLabel() {
        scoreNode.isHidden = gameStats.holeNumber < 3
        // Keep the digits readable as bright planet rims pass under the score.
        let outline = CourseSky.background.withAlphaComponent(0.9)
        strokesLabel.attributedText = .stylized(string: "\(gameStats.completedHolesStrokes)",
                                               size: 19, weight: .heavy, rounded: true, outline: outline)
        holeLabel.attributedText = .stylized(string: "+\(gameStats.holeStrokes)",
                                            size: 16, weight: .bold, rounded: true,
                                            color: SKColor(red: 0.83, green: 0.78, blue: 1, alpha: 1),
                                            outline: outline)
        holeLabel.position = CGPoint(x: strokesLabel.frame.maxX + 7, y: -1)
        updateShotHint()
    }

    // MARK: - Round offer

    private var offerTee: CGPoint {
        unlockLevelsNode.convert(.zero, from: player)
    }

    private func layoutOffer() {
        unlockLevelsNode.courseZoom = cameraNode.xScale
        unlockLevelsNode.courseRimAlpha = player.rimAlpha
        let bounds = CGRect(origin: .zero, size: size)
        unlockLevelsNode.layout(size: offerViewport?.size ?? size,
                                safeArea: offerViewport?.safeArea ?? bounds)
        if !isTransitioning {
            unlockLevelsNode.animateEntry(at: CGFloat(UnlockLevelsNode.entryDuration), from: .zero)
        }
    }

    func presentOffer(animated: Bool) {
        let offer = unlockLevelsNode
        offer.acceptsInput = false
        updatePlayButton()
        cameraNode.addChild(offer)
        layoutOffer()
        player.isHidden = true
        if animated {
            func frame(_ scene: GameScene, _ time: CGFloat) {
                let node = scene.unlockLevelsNode
                let finish = node.convert(CGPoint.zero, from: scene.player)
                node.animateEntry(at: time, from: finish)
            }
            frame(self, 0)
            let entry = SKAction.customAction(withDuration: UnlockLevelsNode.entryDuration) { [weak self] _, t in
                if let scene = self { frame(scene, t) }
            }
            offer.run(.sequence([entry, .run { [weak self] in
                guard let scene = self else { return }
                // Twilight is now opaque. Reveal the saved hole's sky on exit.
                scene.courseSky.show(hole: scene.gameStats.holeNumber)
                scene.cameraNode.position = scene.levels[0].position
                scene.activeLevelGoalNode?.alpha = 1
                scene.updateScoreLabel()
                scene.isTransitioning = false
                scene.unlockLevelsNode.acceptsInput = true
                scene.refreshUnlock()
            }]))
        } else {
            offer.acceptsInput = true
        }
        store.prepareOffer()
        if let details = store.offer { offer.update(details) }
    }

    func dismissOffer() {
        guard unlockLevelsNode.acceptsInput else { return }
        pressedAction = nil
        unlockLevelsNode.acceptsInput = false
        updateScoreLabel()
        guard previousFrame != nil else {
            unlockLevelsNode.removeFromParent()
            player.isHidden = false
            launchConfirmedShotIfNeeded()
            return
        }
        isTransitioning = true
        resumeFrameRate()
        let exit = SKAction.customAction(withDuration: UnlockLevelsNode.exitDuration) { [weak self] _, t in
            guard let scene = self else { return }
            scene.unlockLevelsNode.animateExit(at: t, tee: scene.offerTee)
        }
        unlockLevelsNode.run(.sequence([exit, .run { [weak self] in
            guard let scene = self else { return }
            scene.player.isHidden = false
            scene.unlockLevelsNode.removeFromParent()
            scene.isTransitioning = false
            scene.launchConfirmedShotIfNeeded()
        }]))
    }

    func refreshUnlock() {
        if store.hasUnlimited {
            if previewingShot && round.putt == nil {
                previewingShot = false
                updateShotHint()
            }
        }
        if checkingShot && unlockLevelsNode.parent == nil { return }
        if isTransitioning {
            if unlockLevelsNode.parent != nil, let details = store.offer { unlockLevelsNode.update(details) }
            return
        }
        guard needsUnlock else {
            if unlockLevelsNode.parent != nil {
                dismissOffer()
            } else if store.hasUnlimited {
                launchConfirmedShotIfNeeded()
            }
            return
        }
        if unlockLevelsNode.parent == nil { presentOffer(animated: false) }
        guard let offer = store.offer else { return }
        updatePlayButton()
        unlockLevelsNode.update(offer)
        if !didShowPrice, offer.price != nil, !offer.state.isBusy {
            didShowPrice = true
            AnalyticsUtility.shared.queue(event: "unlimitedOfferShown",
                                          parameters: ["number": gameStats.holeNumber.description])
            AnalyticsUtility.shared.flushQueue()
        }
    }

    // MARK: - Level management

    private func attach(_ level: LevelNode) {
        level.goalNode.gravityField.isEnabled = false
        addChild(level)
        planetNodesWorldSpace.append(level.localSpacePlanets.mapValues { $0.offset(by: level.position) })
    }

    private func addLevel() {
        let level = LevelNode.courseHole(number: gameStats.holeNumber + levels.count,
                                         seed: courseSky.route.seed)
        if let previous = levels.last ?? lastLevel {
            level.position = previous.position + previous.goalRectLocalSpace.center - level.startRectLocalSpace.center
        }
        levels.append(level)
        attach(level)
    }

    func moveToNextLevel(duration requestedDuration: TimeInterval? = nil) {
        guard !isTransitioning, !needsUnlock, gameStats.holeStrokes > 0 else { return }
        let distance = cameraNode.position.distance(to: levels[1].position)
        let travel = Design.levelTransitionDuration + 0.00085 * (Double(distance) - 670)
        let duration = requestedDuration ?? min(1.70, max(1.20, travel))
        let earnedRound = round.finishHole(gameStats)
        previewingShot = false
        offerMessage = nil
        gameStats.completedHole()
        restingPosition = nil
        #if !targetEnvironment(simulator)
        if view != nil { leaderboardUtility.submit(stats: gameStats) }
        #endif

        if let previous = lastLevel {
            if duration == 0 { previous.removeFromParent() }
            else { previous.run(.remove(after: duration)) }
            planetNodesWorldSpace.removeFirst()
        }
        if duration > 0 {
            tee?.run(.sequence([.fadeOut(withDuration: 0.24), .removeFromParent()]))
        } else {
            tee?.removeFromParent()
        }
        lastLevel = levels.removeFirst()
        tee = lastLevel?.goalNode
        addLevel()
        activateLevel(duration: duration, earnedRound: earnedRound)
        if earnedRound {
            persistChallengeOutcome { $0.celebrateRound() }
        } else {
            save()
        }

        if gameStats.holeNumber == 3 {
            run(.sequence([.wait(forDuration: duration + 0.1), .run { [weak self] in self?.authenticate() }]))
        }
        #if !os(tvOS) && !targetEnvironment(simulator)
        if !Debugging.isRunningTests, presentingController != nil, view != nil,
           let completed = gameStats.holeStats.last, store.reviewRequestDue(after: completed) {
            run(.sequence([.wait(forDuration: duration + 0.1), .run { [weak self] in
                guard let self, let presenter = self.presentingController, self.view?.scene === self,
                      self.gameStats.holeStats.last == completed else { return }
                #if os(macOS)
                guard presenter.view.window != nil else { return }
                self.store.requestReviewIfDue(after: completed) { AppStore.requestReview(in: presenter) }
                #else
                guard let scene = presenter.view.window?.windowScene else { return }
                self.store.requestReviewIfDue(after: completed) { AppStore.requestReview(in: scene) }
                #endif
            }]))
        }
        #endif
    }

    private func activateLevel(duration transitionDuration: TimeInterval, earnedRound: Bool = false) {
        let animate = transitionDuration > 0
        isTransitioning = animate
        prepareOfferAtRest = gameStats.holeNumber == round.freeThrough && !store.hasUnlimited
        if prepareOfferAtRest { didShowPrice = false }
        if !animate || !needsUnlock { updateScoreLabel() }
        AnalyticsUtility.shared.flushQueue()

        let level = levels[0]
        let goal = level.goalNode
        goal.gravityField.isEnabled = true
        activeLevelGoalNode = goal
        activeLevelGoalNodeWorldSpace = level.goalRectLocalSpace.offset(by: level.position)
        resetPlayerPosition(to: restingPosition)
        guard animate else {
            goal.alpha = 1
            cameraNode.position = level.position
            courseSky.show(hole: gameStats.holeNumber)
            if round.putt?.isChallenge != true { refreshUnlock() }
            return
        }

        let ace = gameStats.holeStats.last?.strokes == 1
        tee?.becomeTee(duration: transitionDuration, ace: ace)
        #if os(iOS)
        if ace && transitionDuration >= Design.captureHold { highlightAce(at: player.position) }
        #endif

        if needsUnlock {
            // Finish here. Move to the next numbered hole behind Twilight.
            presentOffer(animated: true)
            return
        }

        let hold = min(earnedRound ? 0.42 : Design.captureHold, transitionDuration)
        let glide = transitionDuration - hold
        let move = SKAction.move(to: level.position, duration: glide)
        move.timingFunction = Design.levelTransitionTimingFunction
        courseSky.glide(to: gameStats.holeNumber, after: hold, duration: glide)
        // Give the eye a destination before the camera comes to rest.
        let revealBy = max(0, transitionDuration - 1.0 / 15)
        let fade = min(0.53, revealBy)
        goal.run(.sequence([.wait(forDuration: revealBy - fade), .fadeIn(withDuration: fade)]))
        cameraNode.run(.sequence([.wait(forDuration: hold), move, .run { [weak self] in
            guard let self = self else { return }
            self.courseSky.show(hole: self.gameStats.holeNumber)
            self.isTransitioning = false
        }]))
    }

    // MARK: - Aiming -

    func resumeFrameRate() {
        restingSince = nil
        if let view = view, view.preferredFramesPerSecond != activeFrameRate {
            view.preferredFramesPerSecond = activeFrameRate
        }
    }

    func setTargeting(startLocation: CGPoint) {
        guard canPlay else { return }
        resumeFrameRate()
        aimAssist.removeAllActions()
        aimAssist.update(tailLength: 0)
        // Keep the pull fixed under the finger if the zoom is still settling.
        dragOrigin = cameraNode.convert(startLocation, from: self)
        player.removeAction(forKey: "return")
        player.alpha = 1
        aimAssist.position = player.position
        aimAssist.run(.fadeIn(withDuration: 0.08))
    }

    func setTargeting(pullBackLocation: CGPoint) {
        guard canPlay else { return }
        let pull = cameraNode.convert(pullBackLocation, from: self) - dragOrigin
        let magnitude = hypot(pull.x, pull.y)
        let angle = -atan2(pull.x, pull.y)
        aimAssist.zRotation = angle + CGFloat.pi

        let length = min(magnitude, Design.maximumPull)
        aimAssist.update(tailLength: length)
    }

    func finishedTargeting(pullBackLocation: CGPoint) {
        aimAssist.removeAllActions()
        aimAssist.run(.fadeOut(withDuration: 0.10))

        let magnitude = cameraNode.convert(pullBackLocation, from: self).distance(to: dragOrigin)
        guard canPlay, magnitude >= Design.minimumPull, player.physicsBody != nil else { return }
        setTargeting(pullBackLocation: pullBackLocation)

        let power = max(min(magnitude, Design.maximumPull) / 4, 10)
        let impulse = CGPoint(x: -power * sin(aimAssist.zRotation), y: power * cos(aimAssist.zRotation))
        let putt = SavedPutt(impulse: impulse, isChallenge: previewingShot && !store.hasUnlimited)
        round.putt = putt
        if putt.isChallenge {
            // Change the saved score without emitting an event before the local
            // atomic write succeeds. A cloud reply is never a launch permission.
            gameStats.hitShot(power: power, record: false)
            do {
                if let sync = cloudSave {
                    try sync.commit(scene: self)
                } else if view != nil {
                    throw CocoaError(.fileWriteUnknown)
                }
            } catch {
                round.putt = nil
                gameStats.undoUncommittedShot()
                offerMessage = "Couldn’t save your shot. Try again."
                updateShotHint()
                updateScoreLabel()
                return
            }
            offerMessage = nil
            gameStats.recordShot(power: power, paid: false)
            logChallenge("playForItShot", hole: gameStats.holeNumber)
            updateScoreLabel()
            updateShotHint()
            launch(putt)
        } else {
            gameStats.hitShot(power: power, paid: store.hasUnlimited)
            updateScoreLabel()
            save()
            launch(putt)
        }
    }

    func launch(_ putt: SavedPutt) {
        guard isPlayerReadyForHit, round.putt?.id == putt.id,
              let physicsBody = player.physicsBody else { return }
        if putt.isChallenge {
            aimAssist.removeAllActions()
            aimAssist.run(.fadeOut(withDuration: 0.06))
        }
        isPlayerReadyForHit = false
        impactPlanet = nil
        trail.start(at: player.position)

        if let planet = contactPlanet {
            let initalStrength = Design.planetFieldStrength / 100
            planet.gravityField.strength = initalStrength

            let duration: TimeInterval = 1.5
            let action: SKAction = .customAction(withDuration: duration, actionBlock: { _, time in
                let progress = Float(time) / Float(duration)
                let strength = initalStrength + (Design.planetFieldStrength - initalStrength) * progress
                planet.gravityField.strength = strength
            })
            planet.run(action)
            contactPlanet = nil
        }

        cameraNode.removeAction(forKey: "playerZoom")
        player.run(.applyImpulse(putt.impulse.vectorized(), duration: 0.5))

        let action: SKAction = .sequence([
            .wait(forDuration: 0.2),
            .run {
                physicsBody.fieldBitMask = SpriteCategory.player
            }
        ])
        player.run(action)
    }

    // MARK: - Player -

    private func stopBall() {
        player.removeAllActions()
        player.physicsBody?.fieldBitMask = SpriteCategory.none
        player.physicsBody?.velocity = .zero
        player.physicsBody?.isDynamic = false
        contactPlanet = nil
        isPlayerReadyForHit = true
        playerNeedsPhysicsBodyDynamics = false
        playerVelocityModifier = 1
        removeAction(forKey: "resetAction")
        isOffscreenResetQueued = false
        impactPlanet = nil
        player.alpha = 1
        activeLevelGoalNode?.borderNode.setScale(1)
    }

    private func restingZoom(at point: CGPoint) -> CGFloat {
        guard let level = levels.first else { return 1 }
        let offset = point - level.position
        // An adjacent planet can be in play outside the unzoomed viewport.
        let margin: CGFloat = 44
        return min(Design.maximumZoom, max(1, 2 * (abs(offset.x) + margin) / size.width,
                                           2 * (abs(offset.y) + margin) / size.height))
    }

    private func returnToCourse(over duration: TimeInterval, scale: CGFloat = 1) {
        // Interpolate projected size on screen. World scale is its reciprocal.
        let start = 1 / cameraNode.xScale
        let zoom = SKAction.customAction(withDuration: duration) { node, elapsed in
            let t = min(1, elapsed / CGFloat(duration))
            node.setScale(1 / start.lerp(value: 1 / scale, alpha: t * t * (3 - 2 * t)))
        }
        cameraNode.run(.sequence([zoom, .scale(to: scale, duration: 0)]), withKey: "playerZoom")
    }

    func resetPlayerPosition(to position: CGPoint? = nil) {
        guard let level = levels.first else { return }
        stopBall()
        for planets in planetNodesWorldSpace {
            for planet in planets.keys { planet.settleGlow() }
        }
        if let position = position {
            player.position = position
            contactPlanet = touchingPlanet()
        } else {
            let startRectWorldSpace = level.startRectLocalSpace.offset(by: level.position)
            player.position = startRectWorldSpace.center
        }

        // A miss has already started its return. Continue that curve across the reset.
        let scale = position.map(restingZoom(at:)) ?? 1
        if cameraNode.xScale != scale && cameraNode.action(forKey: "playerZoom") == nil {
            if previousFrame == nil { cameraNode.setScale(scale) }
            else { returnToCourse(over: 0.36, scale: scale) }
        }
        player.updateRim(clearance: contactPlanet == nil ? .infinity : 0)
        playerNeedsPhysicsBodyDynamics = true
        trail.finish()
    }

    private func touchingPlanet() -> Planet? {
        guard Debugging.isPlanetInteractionOn else { return nil }
        for planets in planetNodesWorldSpace {
            for (planet, rect) in planets {
                if rect.center.distance(to: player.position) < rect.radius + Design.playerRadius + 1 {
                    return planet
                }
            }
        }
        return nil
    }

    func updateCamera() {
        guard let level = levels.first else { return }
        let offset = player.position - level.position
        let scale = max(1, 0.2 + 2 * abs(offset.x) / levelSize.width,
                        0.2 + 2 * abs(offset.y) / levelSize.height)
        let limit = Design.maximumZoom
        if scale > limit && !isOffscreenResetQueued {
            isOffscreenResetQueued = true
            run(.sequence([
                .wait(forDuration: 0.65),
                .run { [weak self] in self?.returnToCourse(over: 0.60) },
                .wait(forDuration: 0.35),
                .run { [weak self] in
                    guard let self = self else { return }
                    self.gameStats.hitFore()
                    self.restingPosition = nil
                    self.resetPlayerPosition()
                    self.player.alpha = 0
                    self.player.run(.fadeIn(withDuration: 0.16), withKey: "return")
                    self.finishMiss()
                }
            ]), withKey: "resetAction")
        } else if scale <= limit && isOffscreenResetQueued {
            isOffscreenResetQueued = false
            removeAction(forKey: "resetAction")
            cameraNode.removeAction(forKey: "playerZoom")
        }

        guard cameraNode.action(forKey: "playerZoom") == nil else { return }
        let target = 1 / min(scale, limit)
        let current = 1 / cameraNode.xScale
        if current != target {
            let amount = CGFloat(1 - exp(-frameInterval / 0.10))
            let zoom = abs(target - current) < 0.0001 ? target : current.lerp(value: target, alpha: amount)
            cameraNode.setScale(1 / zoom)
        }
    }

    private func updatePlanetLighting() -> CGFloat {
        var clearance = CGFloat.infinity
        for planets in planetNodesWorldSpace {
            for (planet, rect) in planets {
                let delta = player.position - rect.center
                planet.illuminate(offset: delta)
                clearance = min(clearance, hypot(delta.x, delta.y) - rect.radius)
            }
        }
        player.updateRim(clearance: clearance)
        return clearance
    }

    // MARK: - SKScene Overrides -

    override func didFinishUpdate() {
        guard let physicsBody = player.physicsBody else {
            fatalError()
        }

        var clearance = CGFloat.infinity
        if !isPlayerReadyForHit {
            updateCamera()
            clearance = updatePlanetLighting()
        }
        updateDepthNodes()

        guard physicsBody.fieldBitMask == SpriteCategory.player else {
            return
        }

        let playerVelocity = physicsBody.velocity
        let playerVelocityMagnitude = playerVelocity.magnitude()

        let level = levels[0]

        if playerVelocityMagnitude > 0.01 {
            let tee = level.startRectLocalSpace.center + level.position
            trail.follow(player.position, tee: tee, cup: activeLevelGoalNodeWorldSpace?.center,
                         surfaceClearance: clearance)
        }

        // The original drag constants describe one 60 Hz tick. Applying
        // them once per display frame made the cup take longer at 120 Hz.
        if playerVelocityModifier != 1 {
            let drag = pow(playerVelocityModifier, CGFloat(frameInterval * 60))
            physicsBody.velocity = CGVector(dx: playerVelocity.dx * drag, dy: playerVelocity.dy * drag)
        }

        // Keep the existing bounce. Before saving a landing, check the actual
        // surface again in case contact ended between physics callbacks.
        let slowEnoughToRest = playerVelocityMagnitude < 4
        if contactPlanet == nil || slowEnoughToRest { contactPlanet = touchingPlanet() }

        var newPlayerVelocityModifier: CGFloat = 1
        if let planet = contactPlanet {
            newPlayerVelocityModifier = 0.9
            // Beyond the zoom limit the ball can still rebound into play.
            // Don't let a slow bounce cancel the reset and save an offscreen lie.
            if slowEnoughToRest && !isOffscreenResetQueued {
                resetPlayerPosition(to: player.position)
                contactPlanet = planet
                restingPosition = player.position
                finishMiss()
                return
            }
        }

        guard let goalNode = activeLevelGoalNode,
            let goalRect = activeLevelGoalNodeWorldSpace else {
                return
        }

        let dist = goalRect.center.distance(to: player.position) - Design.playerRadius

        // A tiny intake anticipates the outward pulse when the putt drops.
        let capture = min(1, max(0, (goalRect.radius - dist) / goalRect.radius))
        goalNode.borderNode.setScale(1 - 0.065 * capture)
        if dist < goalRect.radius * 2 {
            goalNode.label.alpha = max(0, (dist - 10) / (goalRect.radius * 2 - 10))
        } else {
            goalNode.label.alpha = 1
        }

        if dist < goalRect.radius * 1.5 {
            goalNode.gravityField.isExclusive = true
            goalNode.gravityField.strength = 4.25

            // Once the center is inside one ball radius and moving less than
            // one unit per 60 Hz tick, ease the last few pixels to dead center.
            // Tiny gravity oscillations otherwise delay scoring at higher rates.
            if dist < 0 && playerVelocityMagnitude < 60 {
                physicsBody.fieldBitMask = SpriteCategory.none
                physicsBody.velocity = .zero
                physicsBody.isDynamic = false
                let settle = SKAction.move(to: goalRect.center, duration: 0.08)
                settle.timingMode = .easeOut
                player.run(.sequence([settle, .run { [weak self] in
                    self?.hapticsUtility.playCompletedHole()
                    self?.moveToNextLevel()
                }]))
                return
            } else if dist < goalRect.radius / 5 {
                newPlayerVelocityModifier = 0.48
                goalNode.gravityField.strength = 0.25
            } else {
                newPlayerVelocityModifier = 0.69
            }

        } else {
            goalNode.gravityField.isExclusive = false
            goalNode.gravityField.strength = Design.goalFieldStrength
        }

        playerVelocityModifier = newPlayerVelocityModifier
    }

    override func didSimulatePhysics() {
        if playerNeedsPhysicsBodyDynamics {
            playerNeedsPhysicsBodyDynamics = false
            player.physicsBody?.isDynamic = true
        }
    }

    // One first playable arrival per hole in this live scene, not a saved analytics flag.
    func takePlayableHoleArrival() -> Int? {
        let number = gameStats.holeNumber
        guard lastArrivedHole != number, canPlay else { return nil }
        lastArrivedHole = number
        return number
    }

    override func update(_ currentTime: TimeInterval) {
        #if !targetEnvironment(simulator)
        if presentingController != nil, view != nil, !Debugging.isRunningTests,
           let number = takePlayableHoleArrival() {
            AnalyticsUtility.shared.queue(event: "holeStarted", parameters: ["number": number.description])
        }
        #endif
        if let previous = previousFrame {
            let dt = currentTime - previous
            // A suspension is not a long physics step.
            frameInterval = dt > 0 && dt < 0.1 ? dt : 1.0 / 60
        }
        previousFrame = currentTime
        // Only the slow rotation of the cup remains when the course is at rest.
        // Leave enough time for the shot trail and the camera to settle first.
        if isTransitioning || isTargetingInput || checkingShot || !isPlayerReadyForHit {
            restingSince = nil
        } else if let start = restingSince {
            if prepareOfferAtRest && currentTime - start > 0.15 {
                prepareOfferAtRest = false
                unlockLevelsNode.prepareArtwork()
            }
            if currentTime - start > 0.8, let view = view, view.preferredFramesPerSecond > 30 {
                view.preferredFramesPerSecond = 30
            }
        } else {
            restingSince = currentTime
        }
        guard currentTime - lastTick >= 1 else { return }
        lastTick = currentTime
        if !isTransitioning && !checkingShot && !needsUnlock && gameStats.holeStrokes > 0 {
            gameStats.holeDuration += 1
        }
    }

    override func didMove(to view: SKView) {
        store.startObserving()
        setupScene()
        if !gameStats.holeStats.isEmpty { authenticate() }
    }

    // MARK: - Game Center

    func authenticate() {
        #if !targetEnvironment(simulator)
        guard let presenter = presentingController else { return }
        leaderboardUtility.authenticate(authController: { [weak presenter] controller in
            presenter?.present(controller, animated: true, completion: nil)
        }, completion: { [weak self] isAuthenticated in
            self?.leaderboardButton.isEnabled = isAuthenticated
        })
        #endif
    }

    func showLeaderboard() {
        guard leaderboardUtility.isAuthenticated else {
            authenticate()
            return
        }
        guard let presenter = presentingController, presenter.view.window != nil else { return }
        leaderboardUtility.showLeaderboards(from: presenter)
    }

    func debugMove(x: CGFloat, y: CGFloat) {
        cameraNode.run(.moveBy(x: x, y: y, duration: 0.1))
    }
}
