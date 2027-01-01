//
//  AppDelegate.swift
//  Gravity Putt macOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Cocoa
import FirebaseCore
import FirebaseAnalytics

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": true])
        if !Debugging.isRunningTests {
            FirebaseApp.configure()
            Analytics.setUserID(nil)
            Analytics.setConsent([.analyticsStorage: .granted, .adStorage: .denied, .adUserData: .denied, .adPersonalization: .denied])
            Analytics.setAnalyticsCollectionEnabled(true)
            AnalyticsUtility.shared.startPlayerIdentity()
        }
    }


    func applicationWillTerminate(_ notification: Notification) {
        SaveUtility.finishPendingWrites()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

}
