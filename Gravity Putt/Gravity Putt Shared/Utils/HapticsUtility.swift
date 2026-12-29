//
//  HapticUtility.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/10/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import CoreGraphics

#if os(macOS) || os(tvOS)
class HapticsUtility {
    func playCompletedHole() {}
    func playHitPlanet(normalizedImpact: CGFloat) {}
}
#else

import Combine
import CoreHaptics
import UIKit

class HapticsUtility {

    // MARK: - Properties -

    private let supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var engineActive = false
    private var lastPlaybackDate: Date?
    private var launchSubscriber: AnyCancellable?

    // MARK: - Initalization -

    init() {
        guard supportsHaptics else { return }
        guard let engine = try? CHHapticEngine() else { return }
        self.engine = engine
        engine.stoppedHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.engineActive = false }
        }
        engine.resetHandler = { [weak self] in
            DispatchQueue.main.async {
                self?.engineActive = false
                self?.startEngine()
            }
        }
        launchSubscriber = NotificationCenter.default
            .publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.startEngine() }
        startEngine()
    }

    private func startEngine() {
        guard !engineActive, let engine = engine else { return }
        do {
            try engine.start()
            engineActive = true
        } catch {
            engineActive = false
        }
    }

    // MARK: - Play -

    func playCompletedHole() {
        guard supportsHaptics else { return }
        if let date = lastPlaybackDate?.timeIntervalSinceNow, abs(date) < 0.01 {
            return
        }
        lastPlaybackDate = Date()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func playHitPlanet(normalizedImpact: CGFloat) {
        guard supportsHaptics, let engine = engine else { return }
        if let date = lastPlaybackDate?.timeIntervalSinceNow, abs(date) < 0.01 {
            return
        }
        lastPlaybackDate = Date()

        startEngine()

        let impact = sqrt(normalizedImpact)
        do {
            let volume = CGFloat(0.1).lerp(value: 1, alpha: impact)
            let decay = CGFloat(0).lerp(value: 0.1, alpha: impact)
            let audioEvent = CHHapticEvent(eventType: .audioContinuous, parameters: [
                CHHapticEventParameter(parameterID: .audioPitch, value: -0.15),
                CHHapticEventParameter(parameterID: .audioVolume, value: Float(volume)),
                CHHapticEventParameter(parameterID: .decayTime, value: Float(decay)),
                CHHapticEventParameter(parameterID: .sustained, value: 0)
            ], relativeTime: 0)

            let sharpness = CGFloat(0.0).lerp(value: 1, alpha: impact)
            let intensity = CGFloat(0.4).lerp(value: 1, alpha: impact)
            let hapticEvent = CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness)),
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity))
            ], relativeTime: 0)

            let pattern = try CHHapticPattern(events: [audioEvent, hapticEvent], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Interrupted feedback should never interrupt ball physics.
            engineActive = false
        }
    }

}
#endif
