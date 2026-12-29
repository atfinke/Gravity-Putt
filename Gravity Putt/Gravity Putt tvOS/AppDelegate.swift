//
//  AppDelegate.swift
//  Gravity Putt tvOS
//
//  Created by Andrew Finke on 3/13/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import UIKit
#if !targetEnvironment(simulator)
import FirebaseCore
#endif

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if !targetEnvironment(simulator)
        if !Debugging.isRunningTests { FirebaseApp.configure() }
        #endif

        let window = UIWindow(frame: UIScreen.main.bounds)
        let controller = GameViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        return true
    }

}
