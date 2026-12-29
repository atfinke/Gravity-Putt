//
//  GameStats.swift
//  Gravity Putt
//
//  Created by Andrew Finke on 4/8/20.
//  Copyright © 2020 Andrew Finke. All rights reserved.
//

import Foundation
import CoreGraphics

final class GameStats: Codable, Equatable {
    private(set) var holeStrokes = 0
    var holeDuration = 0
    private(set) var fores = 0
    private(set) var holeStats: [HoleStat]

    init(holeStats: [HoleStat] = []) {
        self.holeStats = holeStats
    }

    var holeNumber: Int { (holeStats.last?.number ?? 0) + 1 }
    var completedHolesStrokes: Int { holeStats.reduce(0) { $0 + $1.strokes } }
    var aces: Int { holeStats.filter { $0.strokes == 1 }.count }

    func completedHole() {
        let stat = HoleStat(n: holeNumber, d: holeDuration, s: holeStrokes)
        holeStats.append(stat)
        if stat.strokes == 1 {
            AnalyticsUtility.shared.queue(event: "ace", parameters: ["number": stat.number.description])
        }
        AnalyticsUtility.shared.queue(event: "completedHole", parameters: [
            "number": stat.number.description,
            "duration": stat.duration.description,
            "strokes": stat.strokes.description
        ])
        if stat.number == 18 || stat.number == 19 {
            AnalyticsUtility.shared.queue(event: "completed\(stat.number)", parameters: nil)
        }
        holeStrokes = 0
        holeDuration = 0
    }

    func hitShot(power: CGFloat, paid: Bool = false, record: Bool = true) {
        holeStrokes += 1
        if record { recordShot(power: power, paid: paid) }
    }

    func undoUncommittedShot() { holeStrokes -= 1 }

    func recordShot(power: CGFloat, paid: Bool) {
        AnalyticsUtility.shared.queue(event: "stroke", parameters: [
            "power": Int(power).description,
            "number": holeNumber.description
        ])
        if paid && holeNumber == 19 && holeStrokes == 1 {
            AnalyticsUtility.shared.queue(event: "unlimitedPlayed", parameters: ["number": holeNumber.description])
        }
    }

    func hitFore() {
        fores += 1
        AnalyticsUtility.shared.queue(event: "fore", parameters: nil)
    }

    static func == (lhs: GameStats, rhs: GameStats) -> Bool {
        lhs.holeStrokes == rhs.holeStrokes && lhs.holeDuration == rhs.holeDuration &&
            lhs.fores == rhs.fores && lhs.holeStats == rhs.holeStats
    }
}
