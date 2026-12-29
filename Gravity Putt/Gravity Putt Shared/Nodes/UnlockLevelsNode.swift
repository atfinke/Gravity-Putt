//
//  UnlockLevelsNode.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import SpriteKit

final class UnlockLevelsNode: SKNode {
    enum Action { case buy, retry, restore, play }

    // Separate layers let the course hand off a single ball to an empty cup.
    let sky = SKNode()
    let planets = SKNode()
    let target = SKNode()
    let ball = SKNode()
    let controls = SKNode()
    var acceptsInput = false
    var courseZoom: CGFloat = 1
    var courseRimAlpha: CGFloat = 0
    private let ballRim = Player.makeRim(diameter: 11.6)
    private let playLabel = SKLabelNode()
    private var checkingShot = false
    private var dots = [SKSpriteNode]()

    private let glints = SKNode()
    private let column = SKNode()
    private let subtitle = SKLabelNode()
    private lazy var button = SKSpriteNode(
        texture: CircleRenderer.texture(width: 672, height: 159) { ctx in
            ctx.setFillColor(red: 0.49, green: 0.97, blue: 0.76, alpha: 1)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 672, height: 159),
                               cornerWidth: 79.5, cornerHeight: 79.5, transform: nil))
            ctx.fillPath()
        }, size: CGSize(width: 224, height: 53))
    private let buttonLabel = SKLabelNode()
    private lazy var playButton = SKSpriteNode(
        texture: CircleRenderer.texture(width: 468, height: 159) { ctx in
            ctx.setFillColor(red: 0.14, green: 0.10, blue: 0.34, alpha: 0.52)
            ctx.setStrokeColor(red: 0.87, green: 0.83, blue: 1, alpha: 0.86)
            ctx.setLineWidth(4)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 2.5, y: 2.5, width: 463, height: 154),
                               cornerWidth: 77, cornerHeight: 77, transform: nil))
            ctx.drawPath(using: .fillStroke)
        }, size: CGSize(width: 156, height: 53))
    private let buttonGap: CGFloat = 14
    private let restore = SKLabelNode()
    private var currentOffer: Store.Offer?
    private var priceUnavailable: Bool { currentOffer?.price == nil && currentOffer?.loadingPrice == false }
    private var playAvailable = false
    private var playMessage: String?
    private var purchaseAction: Action?
    private var canRestore = false

    var buyPoint: CGPoint { convert(button.position, from: column) }
    var playPoint: CGPoint { convert(playButton.position, from: column) }
    var restorePoint: CGPoint { convert(restore.position, from: column) }

    override init() {
        super.init()
        zPosition = 10
        for (layer, z) in [(sky, 0), (planets, 5), (target, 10), (ball, 20), (controls, 30)] {
            layer.zPosition = CGFloat(z)
            addChild(layer)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // The viewport and UIKit safe rect arrive in points. Keep the artwork out
    // of the startup path and the handoff positions in camera-centered points.
    func layout(size: CGSize, safeArea: CGRect) {
        guard size.width > 0, size.height > 0 else { return }
        prepareArtwork()
        let safe = safeArea.isEmpty ? CGRect(origin: .zero, size: size) : safeArea
        let scale = min(1.35, size.height / 390, safe.height / 356, safe.width / 620)
        let half = CGPoint(x: size.width / 2, y: size.height / 2)
        let centerY = min(max(half.y, safe.minY + 156 * scale), safe.maxY - 156 * scale)
        let center = CGPoint(x: safe.midX - half.x, y: half.y - centerY)
        backdrop.size = size
        stars.setScale(max(size.width / 1688, size.height / 780))

        // Reserve the full row even while checking eligibility so the planets
        // never jump when Play for It appears on a narrow screen.
        let clearance = ((button.size.width + buttonGap + playButton.size.width) / 2 + 12) * scale
        violet.position = CGPoint(x: min(23 * scale - half.x, center.x - clearance - 116 * scale),
                                  y: -size.height * 0.22)
        blue.position = CGPoint(x: half.x - 62 * scale, y: half.y - 51 * scale)
        amber.position = CGPoint(x: max(size.width * 0.313, center.x + clearance + 32 * scale),
                                 y: -size.height * 0.23)
        for planet in [violet, blue, amber] { planet.setScale(scale) }

        let destination = center + CGPoint(x: 0, y: 113 * scale)
        if ball.position == target.position { ball.position = destination }
        target.position = destination
        glints.position = destination
        glints.setScale(scale)
        cup.setScale(70 * scale / cup.borderNode.size.width)
        column.setScale(scale)
        column.position = center
    }

    func setPlayAvailable(_ available: Bool, message: String? = nil,
                          resume: Bool = false, checking: Bool = false) {
        let title = resume ? "Resume Shot" : "Play for It"
        guard playAvailable != available || playMessage != message ||
                playLabel.attributedText?.string != title || checking != checkingShot else { return }
        checkingShot = checking
        playLabel.attributedText = .stylized(string: title, size: 20, weight: .bold, rounded: true)
        playButton.alpha = checking || currentOffer?.state.isBusy == true ? 0.6 : 1
        playAvailable = available
        playMessage = message
        if column.parent != nil { updatePlayLayout() }
    }

    private func updatePlayLayout() {
        button.position.x = playAvailable ? -(playButton.size.width + buttonGap) / 2 : 0
        playButton.isHidden = !playAvailable
        updateSubtitle()
    }

    private func updateSubtitle() {
        let description = priceUnavailable ? "Price unavailable. Try again." : "Unlock unlimited holes with a one-time purchase."
        subtitle.attributedText = .stylized(string: currentOffer?.state.message ?? playMessage ?? description,
                                            size: 18, weight: .medium, rounded: true,
                                            color: SKColor(red: 0.89, green: 0.87, blue: 1, alpha: 1))
        subtitle.setScale(1)
        if subtitle.frame.width > 430 { subtitle.setScale(430 / subtitle.frame.width) }
    }

    // Pricing callbacks never change eligibility or move the controls.
    func update(_ offer: Store.Offer) {
        currentOffer = offer
        updateSubtitle()
        let fallback = offer.state.isBusy ? "Please wait…" : (offer.loadingPrice ? "Loading…" : "Check Price")
        let title = offer.price.map { "Unlock for \($0)" } ?? fallback
        buttonLabel.attributedText = .stylized(string: title, size: 21, weight: .bold, rounded: true,
                                               color: SKColor(red: 0.05, green: 0.20, blue: 0.21, alpha: 1))
        buttonLabel.setScale(1)
        if buttonLabel.frame.width > 194 { buttonLabel.setScale(194 / buttonLabel.frame.width) }
        purchaseAction = offer.loadingPrice || offer.state.isBusy ? nil : (priceUnavailable ? .retry : .buy)
        canRestore = !offer.state.isBusy
        button.alpha = purchaseAction == nil ? 0.64 : 1
        playButton.alpha = checkingShot || offer.state.isBusy ? 0.6 : 1
        restore.alpha = canRestore ? 1 : 0.6
    }

    func action(at point: CGPoint) -> Action? {
        guard acceptsInput, column.parent != nil else { return nil }
        let local = column.convert(point, from: self)
        // Expand tap targets away from one another in short landscape windows.
        let height = min(86, max(44 / column.yScale, 44))
        let separation = button.position.y - restore.position.y
        let outset = max(0, (height + 2 - separation) / 2)
        if abs(local.y - (button.position.y + outset)) <= max(button.size.height, height) / 2 {
            if abs(local.x - button.position.x) <= button.size.width / 2 { return purchaseAction }
            if playAvailable && !checkingShot && currentOffer?.state.isBusy != true &&
                abs(local.x - playButton.position.x) <= playButton.size.width / 2 {
                return .play
            }
        }
        if canRestore && abs(local.x) <= 94 && abs(local.y - (restore.position.y - outset)) <= height / 2 {
            return .restore
        }
        return nil
    }

    private lazy var backdrop = SKSpriteNode(texture: CircleRenderer.texture(width: 2, height: 256) { ctx in
        let gradient = CGGradient(colorsSpace: CircleRenderer.colorSpace, colors: [
            CGColor(red: 0.22, green: 0.13, blue: 0.44, alpha: 1),
            CGColor(red: 0.13, green: 0.10, blue: 0.33, alpha: 1),
            CGColor(red: 0.095, green: 0.075, blue: 0.27, alpha: 1)
        ] as CFArray, locations: [0, 0.52, 1])!
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
    })
    private lazy var stars = StarDepthNode(texture: StarTextureCreator.distant, parallax: 0)
    private lazy var violet = planet(radius: 116, color: PlanetArtwork.palette[0])
    private lazy var blue = planet(radius: 76, color: PlanetArtwork.palette[2])
    private lazy var amber = planet(radius: 32, color: PlanetArtwork.palette[3])
    private lazy var cup = Goal(levelNumber: 0)

    private func planet(radius: CGFloat, color: SKColor) -> SKSpriteNode {
        let surface = SKSpriteNode(texture: PlanetArtwork.surface(color),
                                   size: CGSize(width: radius * 2, height: radius * 2))
        let glow = SKSpriteNode(texture: PlanetArtwork.field, color: color,
                                size: CGSize(width: radius * 6, height: radius * 6))
        glow.colorBlendFactor = 1
        glow.alpha = 0.8
        glow.blendMode = .add
        glow.zPosition = -1
        surface.addChild(glow)
        return surface
    }

    // Prepare the art during a quiet moment on 18. Loading a price remains
    // part of presenting the offer and only happens after the hole is made.
    func prepareArtwork() {
        guard sky.children.isEmpty else { return }
        sky.addChild(backdrop)
        stars.cover(CGSize(width: 1688, height: 780))
        stars.follow(.zero)
        stars.zPosition = 1
        sky.addChild(stars)
        for planet in [violet, blue, amber] { planets.addChild(planet) }

        cup.makeDecorative()
        cup.zPosition = 0
        target.addChild(cup)
        glints.zPosition = 1
        planets.addChild(glints)
        for (x, y, side) in [(41, 31, 10), (-142, 27, 6), (219, -10, 7), (-226, -156, 9)] {
            let star = SKSpriteNode(texture: Goal.glint, size: CGSize(width: side, height: side))
            star.position = CGPoint(x: x, y: y)
            star.alpha = side == 10 ? 1 : 0.7
            glints.addChild(star)
        }
        let glow = SKSpriteNode(texture: CircleRenderer.glow([(0, 0.42), (0.36, 0.16), (1, 0)], pixels: 80),
                                size: CGSize(width: 44, height: 44))
        glow.blendMode = .add
        glow.zPosition = -1
        ball.addChild(glow)
        ball.addChild(ballRim)
        ball.addChild(SKSpriteNode(texture: CircleRenderer.dot, size: CGSize(width: 11.6, height: 11.6)))

        for _ in 0..<9 {
            let dot = SKSpriteNode(texture: CircleRenderer.dot, size: CGSize(width: 4.4, height: 4.4))
            dot.zPosition = 8
            dot.isHidden = true
            dots.append(dot)
            addChild(dot)
        }

        controls.addChild(column)
        let heading = SKLabelNode()
        heading.attributedText = .stylized(string: "Keep putting", size: 40, weight: .heavy, rounded: true)
        restore.attributedText = .stylized(string: "Restore Purchase", size: 17, weight: .semibold, rounded: true)
        for (label, y) in [(heading, 46), (subtitle, -1), (restore, -130)] {
            label.verticalAlignmentMode = .center
            label.position.y = CGFloat(y)
            column.addChild(label)
        }
        button.position.y = -66
        column.addChild(button)
        buttonLabel.verticalAlignmentMode = .center
        buttonLabel.zPosition = 1
        button.addChild(buttonLabel)
        playButton.position = CGPoint(x: (button.size.width + buttonGap) / 2, y: button.position.y)
        column.addChild(playButton)
        playLabel.verticalAlignmentMode = .center
        playLabel.zPosition = 1
        playButton.addChild(playLabel)
        updatePlayLayout()
    }
}

extension UnlockLevelsNode {
    static let entryDuration: TimeInterval = 1.48
    static let exitDuration: TimeInterval = 1.12

    /// A single visible ball carries the completed putt into the offer.
    func animateEntry(at time: CGFloat, from finish: CGPoint) {
        let t = smooth(time, 0.52, 1.14)
        sky.alpha = smooth(time, 0.32, 0.66)
        ballRim.alpha = courseRimAlpha * (1 - sky.alpha)
        planets.alpha = smooth(time, 0.62, 1.04)
        glints.alpha = smooth(time, 1.12, 1.31)
        target.alpha = smooth(time, 0.66, 0.88)
        let pulse = smooth(time, 1.11, 1.20) - smooth(time, 1.20, 1.39)
        target.setScale(0.92 + 0.08 * target.alpha + 0.08 * pulse)
        controls.alpha = smooth(time, 1.15, CGFloat(Self.entryDuration))
        controls.position.y = -7 * column.xScale * (1 - controls.alpha)

        let path = flight(to: finish)
        target.zRotation = gateAngle(path, side: .pi / 4) * (1 - smooth(time, 1.04, 1.31))
        ball.position = path(1 - t)
        ball.setScale(courseScale.lerp(value: column.xScale, alpha: t))
        updateTrail(on: path, progress: t, entering: true)
    }

    func animateExit(at time: CGFloat, tee: CGPoint) {
        let t = smooth(time, 0.14, 0.76)
        controls.alpha = 1 - smooth(time, 0, 0.18)
        controls.position.y = -6 * column.xScale * (1 - controls.alpha)
        target.alpha = 1 - smooth(time, 0.27, 0.51)
        target.setScale(1 + 0.07 * smooth(time, 0.08, 0.30))
        planets.alpha = 1 - smooth(time, 0.40, 0.74)
        sky.alpha = 1 - smooth(time, 0.76, 1.12)
        ballRim.alpha = courseRimAlpha * (1 - sky.alpha)
        glints.alpha = 1 - smooth(time, 0.05, 0.26)
        let path = flight(to: tee)
        target.zRotation = gateAngle(path, side: 3 * .pi / 4) * smooth(time, 0, 0.24)
        ball.position = path(t)
        ball.setScale(column.xScale.lerp(value: courseScale, alpha: t))
        updateTrail(on: path, progress: t, entering: false)
    }

    private var courseScale: CGFloat { 2 * (Design.playerRadius + 2) / (xScale * courseZoom * 11.6) }

    private func smooth(_ time: CGFloat, _ begin: CGFloat, _ end: CGFloat) -> CGFloat {
        let t = min(1, max(0, (time - begin) / (end - begin)))
        return t * t * (3 - 2 * t)
    }

    // Keep the apex in the sky even when the course's cup is near the top edge.
    private func flight(to end: CGPoint) -> (CGFloat) -> CGPoint {
        let start = target.position
        let delta = end - start
        // If the lie is directly below the ring, bow sideways to keep
        // the ball from doubling back through the rim.
        if delta.y < -40 * column.xScale && abs(delta.x) < 0.70 * abs(delta.y) {
            let bow = (delta.x < 0 ? -0.15 : 0.15) * abs(delta.y)
            return { t in
                start + delta.scaleComponents(by: t) + CGPoint(x: bow * 4 * t * (1 - t), y: 0)
            }
        }
        let roof = backdrop.size.height / 2 - 14 * column.xScale
        let crest = min(roof, max(start.y, end.y) + 56 * column.xScale)
        let a = CGPoint(x: start.x.lerp(value: end.x, alpha: 0.32), y: crest)
        let b = CGPoint(x: start.x.lerp(value: end.x, alpha: 0.80), y: crest)
        return { t in
            let v = 1 - t
            let left = start.scaleComponents(by: v * v * v) + a.scaleComponents(by: 3 * v * v * t)
            let right = b.scaleComponents(by: 3 * v * t * t) + end.scaleComponents(by: t * t * t)
            return left + right
        }
    }

    // Align the opening between segments with the ball's crossing, then settle upright.
    private func gateAngle(_ path: (CGFloat) -> CGPoint, side: CGFloat) -> CGFloat {
        let estimate = path(0.15)
        let distance = max(1, estimate.distance(to: target.position))
        let delta = path(min(1, 0.15 * 30 * column.xScale / distance)) - target.position
        return (atan2(delta.y, delta.x) - side).remainder(dividingBy: .pi / 2)
    }

    // Both flights leave a short wake. At rest the cup stays completely clear.
    private func updateTrail(on path: (CGFloat) -> CGPoint, progress: CGFloat, entering: Bool) {
        let fade = smooth(progress, 0, 0.16) * (1 - smooth(progress, 0.72, 1))
        for (index, dot) in dots.enumerated() {
            let age = CGFloat(index + 1) / CGFloat(dots.count + 1)
            let prior = progress - 0.48 * age
            dot.isHidden = fade == 0 || prior < 0
            if dot.isHidden { continue }
            dot.position = path(entering ? 1 - prior : prior)
            dot.setScale(column.xScale * (0.82 - 0.46 * age))
            let gap = dot.position.distance(to: ball.position) / column.xScale
            dot.alpha = (1 - age) * fade * smooth(gap, 8, 11)
        }
    }
}
