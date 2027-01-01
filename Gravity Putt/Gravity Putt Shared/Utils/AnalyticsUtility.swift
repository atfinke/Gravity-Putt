//
//  AnalyticsUtility.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/14/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Foundation
import GameKit

#if canImport(FirebaseAnalytics) && !targetEnvironment(simulator)
import FirebaseAnalytics
import FirebaseCore
#endif

class AnalyticsUtility {
    
    static let shared = AnalyticsUtility()
    private let queue = DispatchQueue(label: "com.andrewfinke.space.golf.analytics", qos: .utility)
    private var queued = [(event: String, parameters: [String: String]?)]()
    private var playerObservation: NSObjectProtocol?
    private var hasPlayerIdentity = false
    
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
        return player.teamPlayerID
    }

    private func refreshPlayerIdentity() {
        let identifier = playerAnalyticsID()
        guard identifier != nil || !GKLocalPlayer.local.isAuthenticated else { return }
        queue.async {
            guard identifier != nil || self.hasPlayerIdentity else { return }
            self.flushQueued()
            self.hasPlayerIdentity = identifier != nil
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
