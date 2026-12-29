//
//  GameScene+PlayForIt.swift
//  Gravity Putt
//

import SpriteKit

extension GameScene {
    // Old saves could already have an unseen, random hole after the paywall.
    // Anchor the authored replacement to exactly the same spot in the world.
    func prepareSavedRound() {
        let number = round.freeThrough + 1
        guard !store.hasUnlimited,
              gameStats.holeNumber < number || round.canTry(gameStats),
              let index = levels.firstIndex(where: { $0.number == number }) else { return }
        let old = levels[index]
        let level = LevelNode.courseHole(number: number, seed: courseSky.route.seed)
        level.position = old.position + old.startRectLocalSpace.center - level.startRectLocalSpace.center
        levels[index] = level
        if levels.indices.contains(index + 1) {
            let next = levels[index + 1]
            next.position = level.position + level.goalRectLocalSpace.center - next.startRectLocalSpace.center
        }
    }

    func updatePlayButton() {
        let pending = round.putt?.isChallenge == true
        let available = round.canTry(gameStats) || pending
        let message: String?
        if let status = offerMessage {
            message = status
        } else if pending {
            message = "Your shot is saved. Resume to see where it lands."
        } else if available {
            message = "Unlock unlimited holes or win 18 with one shot."
        } else if gameStats.holeStrokes > 0 {
            message = "Your shot is saved. Continue on hole \(gameStats.holeNumber)."
        } else {
            message = nil
        }
        unlockLevelsNode.setPlayAvailable(available, message: message, resume: pending, checking: checkingShot)
    }

    func playForItSelected() {
        guard needsUnlock, !checkingShot, !isTransitioning, unlockLevelsNode.acceptsInput,
              store.offer?.state.isBusy == false,
              round.canTry(gameStats) || round.putt?.isChallenge == true else { return }
        // Check for a shot already spent on another device before leaving the offer.
        confirmProgress(refresh: true) { scene in
            guard scene.needsUnlock, scene.store.offer?.state.isBusy == false else { return }
            scene.previewingShot = true
            scene.resumeFrameRate()
            scene.dismissOffer()
        }
    }

    func leavePreview() {
        guard previewingShot, canPlay, round.putt == nil else { return }
        isTargetingInput = false
        previewingShot = false
        updateShotHint()
        returnToOffer(after: 0)
    }

    /// Before any challenge physics is visible, commit the exact release to
    /// disk and win the conditional cloud write for this numbered hole.
    func confirmChallenge(_ putt: SavedPutt) {
        confirmProgress { scene in
            guard scene.round.putt?.id == putt.id else { return }
            scene.previewingShot = true
            scene.launchConfirmedShotIfNeeded()
        }
    }

    private func confirmProgress(refresh: Bool = false, _ completion: @escaping (GameScene) -> Void) {
        checkingShot = true
        offerMessage = nil
        // Keep the offer still during a fast reply.
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in
            guard let scene = self, scene.checkingShot else { return }
            scene.offerMessage = "Checking iCloud…"
            scene.updatePlayButton()
            scene.updateShotHint()
        }]), withKey: "shotStatus")
        updatePlayButton()
        updateShotHint()
        let finish: (Bool) -> Void = { [weak self] success in
            guard let scene = self, scene.checkingShot else { return }
            scene.removeAction(forKey: "shotStatus")
            scene.checkingShot = false
            if success {
                scene.offerMessage = nil
            } else if scene.cloudSave?.needsSignIn == true {
                scene.offerMessage = "Sign in to iCloud to play for it."
            } else {
                scene.offerMessage = "Couldn’t sync with iCloud. Try again when connected."
            }
            scene.updateShotHint()
            if success {
                completion(scene)
                // The outgoing buttons and message fade together.
                if !scene.isTransitioning { scene.updatePlayButton() }
            } else {
                scene.aimAssist.run(.fadeOut(withDuration: 0.06))
                scene.updatePlayButton()
                if scene.unlockLevelsNode.parent == nil {
                    scene.previewingShot = false
                    scene.refreshUnlock()
                }
            }
        }
        // Unpresented scenes are used for offline replays and unit tests.
        if let sync = cloudSave {
            sync.confirm(scene: self, refresh: refresh, completion: finish)
        } else {
            finish(view == nil)
        }
    }

    func resumeSavedPutt(_ putt: SavedPutt) {
        if putt.isChallenge && !store.hasUnlimited {
            confirmChallenge(putt)
        } else {
            save()
            launchConfirmedShotIfNeeded()
        }
    }

    func launchConfirmedShotIfNeeded() {
        guard let putt = round.putt, !isTransitioning, !checkingShot,
              !needsUnlock, unlockLevelsNode.parent == nil else { return }
        updateShotHint()
        launch(putt)
    }

    /// A failed challenge is a normal first stroke, including the usual
    /// out-of-bounds reset. Keep the lie and the stroke when buying or restoring.
    func finishMiss() {
        let wasChallenge = round.putt?.isChallenge == true
        round.finishStroke()
        previewingShot = false
        updateShotHint()
        save()
        if wasChallenge {
            logChallenge("playForItMissed", hole: gameStats.holeNumber)
            if needsUnlock { returnToOffer(after: 0.52) }
        }
    }

    private func returnToOffer(after delay: TimeInterval) {
        resumeFrameRate()
        guard previousFrame != nil else { refreshUnlock(); return }
        isTransitioning = true
        run(.sequence([.wait(forDuration: delay), .run { [weak self] in
            guard let scene = self else { return }
            guard scene.needsUnlock else { scene.isTransitioning = false; return }
            scene.presentOffer(animated: true)
        }]))
    }

    func updateShotHint() {
        hint.removeAction(forKey: "roundReward")
        hint.alpha = 0.9
        let preview = previewingShot && round.putt == nil && !checkingShot
        backLabel.isHidden = !preview
        let opening = gameStats.holeNumber == 1 && gameStats.holeStrokes == 0
        let saving = checkingShot && offerMessage != nil && unlockLevelsNode.parent == nil
        hint.isHidden = !opening && !preview && !saving
        if preview {
            hint.attributedText = .stylized(string: "One shot. Sink it to play free through hole \(round.freeThrough + RoundProgress.length).",
                                            size: 16, weight: .semibold, rounded: true,
                                            outline: CourseSky.background)
        } else if saving {
            hint.attributedText = .stylized(string: "Saving your shot…", size: 16,
                                            weight: .semibold, rounded: true, outline: CourseSky.background)
        }
        layoutHint()
    }

    func layoutHint() {
        guard let safe = offerViewport?.safeArea, !hint.isHidden else { return }
        let unit = unlockLevelsNode.xScale
        let left = max(safe.minX * unit - size.width / 2,
                       scoreNode.isHidden ? -size.width / 2 : scoreNode.calculateAccumulatedFrame().maxX + 12 * unit)
        var right = safe.maxX * unit - size.width / 2 - 8 * unit
        // Reserve the destination cup's footprint before the camera starts its glide.
        // A fixed lane keeps the reward still as the new number comes into view.
        if let cup = levels.first?.goalRectLocalSpace,
           abs(cup.center.y - hint.position.y) < cup.radius + 18 * unit {
            right = min(right, cup.center.x - cup.radius - 14 * unit)
        }
        hint.setScale(scoreNode.xScale)
        if hint.frame.width > right - left {
            hint.setScale(hint.xScale * max(1, right - left) / max(1, hint.frame.width))
        }
        let half = hint.frame.width / 2
        hint.position.x = min(right - half, max(left + half, safe.midX * unit - size.width / 2))
    }

    func celebrateRound() {
        logChallenge("playForItWon", hole: gameStats.holeNumber - 1)
        hint.isHidden = false
        hint.alpha = 0
        hint.attributedText = .stylized(string: "Hole in one! Play free through hole \(round.freeThrough).",
                                        size: 17, weight: .bold, rounded: true,
                                        color: SKColor(red: 0.6, green: 1, blue: 0.8, alpha: 1),
                                        outline: CourseSky.background)
        layoutHint()
        hint.run(.sequence([.fadeIn(withDuration: 0.18), .wait(forDuration: 2.15),
                            .fadeOut(withDuration: 0.25), .hide()]), withKey: "roundReward")
    }

    func logChallenge(_ event: String, hole: Int) {
        AnalyticsUtility.shared.queue(event: event, parameters: ["number": hole.description])
        AnalyticsUtility.shared.flushQueue()
    }
}
