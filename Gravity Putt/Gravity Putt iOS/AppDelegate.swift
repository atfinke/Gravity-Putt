//
//  AppDelegate.swift
//  Gravity Putt iOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import UIKit
#if !targetEnvironment(simulator)
import FirebaseCore
import FirebaseAnalytics
#endif

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        
        #if !targetEnvironment(simulator)
        if !Debugging.isRunningTests {
            FirebaseApp.configure()
            Analytics.setUserID(nil)
            Analytics.setConsent([.analyticsStorage: .granted, .adStorage: .denied, .adUserData: .denied, .adPersonalization: .denied])
            Analytics.setAnalyticsCollectionEnabled(true)
            AnalyticsUtility.shared.startPlayerIdentity()
        }
        #endif
        
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Game", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        // Hosted tests own their isolated scene, saves and service fixture.
        // Never open the player's ordinary course merely to run a test on a phone.
        window.rootViewController = Debugging.isRunningTests ? UIViewController() : GameViewController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        SaveUtility.finishPendingWrites()
        AnalyticsUtility.shared.flushQueue()
    }
}
