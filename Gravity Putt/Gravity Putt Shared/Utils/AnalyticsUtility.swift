//
//  AnalyticsUtility.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/14/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Foundation
import GameKit
import CryptoKit

#if canImport(FirebaseAnalytics) && !targetEnvironment(simulator)
import FirebaseAnalytics
import FirebaseCore
#endif

class AnalyticsUtility {
    
    static let shared = AnalyticsUtility()
    private let queue = DispatchQueue(label: "com.andrewfinke.space.golf.analytics", qos: .utility)
    private var queued = [(event: String, parameters: [String: String]?)]()
    private var playerObservation: NSObjectProtocol?
    private var userID: String?
    
    private init() {
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true, block: {_ in
            self.flushQueue()
        })
    }
    
    func flushQueue() {
        queue.async { self.flushQueued() }
    }

    private func flushQueued() {
        for item in queued {
            #if canImport(FirebaseAnalytics) && !targetEnvironment(simulator)
            Analytics.logEvent(item.event, parameters: item.parameters)
            #endif
        }
        queued = []
    }

    static func configure() {
        #if canImport(FirebaseAnalytics) && !targetEnvironment(simulator)
        guard shared.playerObservation == nil else { return }
        FirebaseApp.configure()
        Analytics.setUserID(nil)
        Analytics.setConsent([.analyticsStorage: .granted, .adStorage: .denied, .adUserData: .denied, .adPersonalization: .denied])
        Analytics.setAnalyticsCollectionEnabled(true)
        shared.playerObservation = NotificationCenter.default.addObserver(
            forName: .GKPlayerAuthenticationDidChangeNotificationName, object: nil, queue: .main
        ) { _ in AnalyticsUtility.shared.refreshPlayerIdentity() }
        shared.refreshPlayerIdentity()
        #endif
    }

    private func playerAnalyticsID() -> String? {
        let player = GKLocalPlayer.local
        guard player.isAuthenticated, player.scopedIDsArePersistent(),
              !player.teamPlayerID.isEmpty, player.teamPlayerID != GKPlayerIDNoLongerAvailable else { return nil }
        return SHA256.hash(data: Data(("com.andrewfinke.games.analytics.team-player-id.v1:" + player.teamPlayerID).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    private func refreshPlayerIdentity() {
        let identifier = playerAnalyticsID()
        queue.async {
            guard identifier != self.userID else { return }
            self.flushQueued()
            self.userID = identifier
            #if canImport(FirebaseAnalytics) && !targetEnvironment(simulator)
            Analytics.setUserID(identifier)
            #endif
        }
    }
    
    func queue(event: String, parameters: [String: String]?) {
        guard !Debugging.isRunningTests else { return }
        queue.async {
            self.queued.append((event, parameters))
        }
    }
}
