//
//  Debugging.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/4/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Foundation

struct Debugging {
    static var isRunningTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil || NSClassFromString("XCTestCase") != nil
        #else
        false
        #endif
    }

    static let isLoadingOn: Bool = true
    static let isLevelVizOn: Bool = false
    static let isPlanetInteractionOn: Bool = true
}
