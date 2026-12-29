//
//  CourseArchive.swift
//  Gravity Putt
//

import Foundation
import CoreGraphics

/// The encoded course already contains the tee or resting lie, all three
/// nearby levels and the score. Only the accepted impulse is missing in flight.
struct SavedPutt: Codable, Equatable {
    let id: UUID
    let impulse: CGPoint
    let isChallenge: Bool

    init(impulse: CGPoint, isChallenge: Bool) {
        id = UUID()
        self.impulse = impulse
        self.isChallenge = isChallenge
    }
}

struct RoundProgress: Codable, Equatable {
    static let length = 18
    var freeThrough = length
    var putt: SavedPutt?
    // Two devices can finish the same stroke and generate different next holes.
    // Keep one identity for the whole resulting course, stable across relaunches.
    private(set) var checkpoint: UUID?

    mutating func finishStroke() {
        checkpoint = UUID()
        putt = nil
    }

    func canTry(_ stats: GameStats) -> Bool {
        stats.holeNumber == freeThrough + 1 && stats.holeStrokes == 0 && putt == nil
    }

    mutating func finishHole(_ stats: GameStats) -> Bool {
        defer { finishStroke() }
        guard putt?.isChallenge == true, stats.holeStrokes == 1,
              stats.holeNumber == freeThrough + 1 else { return false }
        freeThrough += Self.length
        return true
    }
}

/// One immutable save, kept whole during sync. A lie from another course
/// must never be combined with this course's planets.
struct CourseArchive {
    struct Position: Equatable {
        let hole: Int
        let strokes: Int
        let putt: UUID?
        let checkpoint: UUID?
        let seed: UInt32
        let freeThrough: Int
        let lie: CGPoint?

        enum Merge { case local, remote, equal }

        func compare(with remote: Position) -> Merge {
            if self == remote { return .equal }
            // An earned round belongs to the player even if a second device
            // advanced the course using a paid unlock.
            if checkpoint == remote.checkpoint && putt == remote.putt &&
                hole == remote.hole && strokes == remote.strokes && seed == remote.seed &&
                freeThrough != remote.freeThrough {
                return freeThrough > remote.freeThrough ? .local : .remote
            }
            if hole != remote.hole { return hole > remote.hole ? .local : .remote }
            if strokes != remote.strokes { return strokes > remote.strokes ? .local : .remote }
            // A resolved shot supersedes its in-flight save. Between two
            // competing releases of the same stroke, the first cloud write wins.
            if (putt == nil) != (remote.putt == nil) { return putt == nil ? .local : .remote }
            return .remote
        }
    }

    let data: Data
    let position: Position

    init(scene: GameScene) throws {
        data = try JSONEncoder().encode(scene)
        position = Position(hole: scene.gameStats.holeNumber, strokes: scene.gameStats.holeStrokes,
                            putt: scene.round.putt?.id, checkpoint: scene.round.checkpoint,
                            seed: scene.courseSky.route.seed,
                            freeThrough: scene.round.freeThrough, lie: scene.restingPosition)
    }

    init(data: Data) throws {
        struct Header: Decodable {
            let gameStats: GameStats
            let round: RoundProgress
            let skySeed: UInt32
            let restingPosition: CGPoint?
        }
        let header = try JSONDecoder().decode(Header.self, from: data)
        self.data = data
        position = Position(hole: header.gameStats.holeNumber, strokes: header.gameStats.holeStrokes,
                            putt: header.round.putt?.id, checkpoint: header.round.checkpoint,
                            seed: header.skySeed,
                            freeThrough: header.round.freeThrough, lie: header.restingPosition)
    }
}
