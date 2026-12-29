//
//  CloudSave.swift
//  Gravity Putt
//

import CloudKit
import SpriteKit

/// A single private record keeps the course, score and any committed putt in
/// the same conditional write. StoreKit ownership is never part of this record.
struct CloudCourse {
    let owner: String
    let record: CKRecord
    let archive: CourseArchive?
}

protocol CourseDatabase {
    typealias Reply = (Result<CloudCourse, Error>) -> Void
    func fetch(_ reply: @escaping Reply)
    func save(_ archive: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply)
}

final class PrivateCourseDatabase: CourseDatabase {
    private lazy var container = CKContainer(identifier: "iCloud.com.andrewfinke.space.golf")
    private let id: CKRecord.ID
    private enum Failure: Error { case unavailable, invalidSave }

    init(recordName: String = "course") {
        id = CKRecord.ID(recordName: recordName)
    }

    func fetch(_ reply: @escaping Reply) {
        container.fetchUserRecordID { [self] user, error in
            guard let owner = user?.recordName else {
                reply(.failure(error ?? Failure.unavailable))
                return
            }
            container.privateCloudDatabase.fetch(withRecordID: id) { [id] record, error in
                if (error as? CKError)?.code == .unknownItem {
                    let empty = CKRecord(recordType: "PuttCourse", recordID: id)
                    reply(.success(CloudCourse(owner: owner, record: empty, archive: nil)))
                    return
                }
                guard let record = record else {
                    reply(.failure(error ?? Failure.unavailable))
                    return
                }
                reply(Result {
                    let data: Data
                    if let inline = record["progress"] as? Data {
                        data = inline
                    } else if let url = (record["archive"] as? CKAsset)?.fileURL {
                        data = try Data(contentsOf: url)
                    } else {
                        throw Failure.invalidSave
                    }
                    return CloudCourse(owner: owner, record: record, archive: try CourseArchive(data: data))
                })
            }
        }
    }

    func save(_ archive: CourseArchive, replacing course: CloudCourse, reply: @escaping Reply) {
        let record = course.record.copy() as! CKRecord
        let file: URL?
        // The lifetime score grows by one entry per hole. Leave room under
        // CloudKit's inline record limit and use an asset for long courses.
        if archive.data.count > 750_000 {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do { try archive.data.write(to: url, options: .atomic) }
            catch { reply(.failure(error)); return }
            file = url
            record["archive"] = CKAsset(fileURL: url)
            record["progress"] = nil
        } else {
            file = nil
            record["archive"] = nil
            record["progress"] = archive.data as NSData
        }
        // CKDatabase.save checks the fetched record's server change tag. Never
        // use a blind overwrite, even for an ordinary background checkpoint.
        container.privateCloudDatabase.save(record) { saved, error in
            if let file = file { try? FileManager.default.removeItem(at: file) }
            if let saved = saved {
                reply(.success(CloudCourse(owner: course.owner, record: saved, archive: archive)))
            } else {
                reply(.failure(error ?? Failure.unavailable))
            }
        }
    }
}

/// Main-thread coordinator. The latest local snapshot supersedes queued writes,
/// but only one cloud operation may be in flight for the current account.
final class CloudSave {
    private static let guest = "signed-out"
    private(set) var needsSignIn = false
    private let disk: SaveUtility
    private let database: CourseDatabase
    private weak var scene: GameScene?
    private var latest: CourseArchive?
    private var remote: CloudCourse?
    private var readingRequired = true
    private var busy = false
    private var generation = 0
    private var conflicts = 0
    private var confirmation: ((Bool) -> Void)?
    private var observers = [NSObjectProtocol]()
    private var retry: DispatchWorkItem?
    private var timeout: DispatchWorkItem?

    init(disk: SaveUtility, database: CourseDatabase = PrivateCourseDatabase()) {
        self.disk = disk
        self.database = database
        #if os(macOS)
        let active = NSApplication.didBecomeActiveNotification
        #else
        let active = UIApplication.didBecomeActiveNotification
        #endif
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: active, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        })
        observers.append(center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            self?.invalidateRequest()
            self?.refresh()
        })
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        retry?.cancel()
        timeout?.cancel()
    }

    func save(_ snapshot: CourseArchive, scene: GameScene) {
        self.scene = scene
        latest = snapshot
        do { try disk.write(snapshot.data, immediately: false) }
        catch { print("Unable to save Gravity Putt: \(error.localizedDescription)") }
        // Recheck a signed-out device on activation, account change or an
        // explicit Play for It tap, instead of asking iCloud on every putt.
        if !needsSignIn { sync() }
    }

    func confirm(scene: GameScene, refresh: Bool = false, completion: @escaping (Bool) -> Void) {
        guard confirmation == nil else { completion(false); return }
        do {
            let snapshot = try CourseArchive(scene: scene)
            try disk.write(snapshot.data, immediately: true)
            self.scene = scene
            latest = snapshot
        } catch {
            completion(false)
            return
        }
        confirmation = completion
        let deadline = DispatchWorkItem { [weak self] in
            // A timed-out write may already be on the server. Invalidate only
            // its callback and fetch the winning record before attempting a resume.
            self?.invalidateRequest()
        }
        timeout = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: deadline)
        // Opening the challenge checks for progress from another device.
        // At release the change tag itself arbitrates competing attempts.
        if refresh { readingRequired = true }
        sync()
    }

    func refresh() {
        readingRequired = true
        sync()
    }

    private func invalidateRequest() {
        generation += 1
        busy = false
        remote = nil
        readingRequired = true
        finish(false)
    }

    private func finish(_ success: Bool) {
        timeout?.cancel()
        timeout = nil
        let callback = confirmation
        confirmation = nil
        callback?(success)
    }

    private func sync() {
        guard !busy, let latest = latest, let scene = scene else { return }
        retry?.cancel()
        retry = nil
        let token = generation
        let reply: CourseDatabase.Reply = { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, token == self.generation else { return }
                self.busy = false
                switch result {
                case .success(let record):
                    if self.needsSignIn {
                        self.needsSignIn = false
                        self.scene?.offerMessage = nil
                        self.scene?.updatePlayButton()
                    }
                    self.remote = record
                    self.sync()
                case .failure(let error):
                    self.failed(error)
                }
            }
        }
        guard !readingRequired, let remote = remote else {
            busy = true
            readingRequired = false
            database.fetch(reply)
            return
        }

        if let owner = disk.owner, owner != remote.owner {
            guard canReplace(scene) else { retryAfter(0.5); return }
            switchAccount(to: remote.owner, archive: remote.archive)
            return
        }

        if let cloud = remote.archive {
            let order = latest.position.compare(with: cloud.position)
            // The earned limit is the only field that can be combined independently
            // of a course. Paid access always comes from the local store.
            if order == .remote || cloud.position.freeThrough > latest.position.freeThrough {
                guard canReplace(scene) else { retryAfter(0.5); return }
                restore(order == .remote ? cloud : latest, owner: remote.owner,
                        through: max(cloud.position.freeThrough, latest.position.freeThrough))
                return
            }
        }
        if disk.owner == nil {
            do { try disk.select(owner: remote.owner, data: latest.data) }
            catch { failed(error); return }
        }
        if remote.archive?.position == latest.position {
            conflicts = 0
            finish(true)
            return
        }
        busy = true
        database.save(latest, replacing: remote, reply: reply)
    }

    private func switchAccount(to owner: String, archive: CourseArchive?) {
        // Decode and stage the destination before switching the disk owner.
        // A corrupt cloud file must never route this player's next shot to it.
        do {
            let local = disk.read(owner: owner)
            let stored = try local.map { try CourseArchive(scene: $0) }
            let next: GameScene
            if let archive = archive, stored?.position.compare(with: archive.position) != .local {
                next = try JSONDecoder().decode(GameScene.self, from: archive.data)
            } else {
                next = local ?? GameScene()
            }
            next.round.freeThrough = max(next.round.freeThrough, local?.round.freeThrough ?? 0,
                                         archive?.position.freeThrough ?? 0)
            try disk.select(owner: owner, data: JSONEncoder().encode(next))
            install(next)
        } catch { failed(error) }
    }

    private func canReplace(_ scene: GameScene) -> Bool {
        scene.isPlayerReadyForHit && !scene.isTransitioning && !scene.isTargetingInput &&
            scene.store.offer?.state.isBusy != true
    }

    private func restore(_ course: CourseArchive, owner: String, through limit: Int) {
        do {
            let next = try JSONDecoder().decode(GameScene.self, from: course.data)
            next.round.freeThrough = limit
            try disk.select(owner: owner, data: JSONEncoder().encode(next))
            install(next)
        } catch {
            failed(error)
        }
    }

    private func install(_ next: GameScene) {
        guard let current = scene, let replace = current.replaceScene else { finish(false); return }
        confirmation = nil
        finish(false)
        current.resumeFrameRate()
        current.cloudSave = nil
        next.cloudSave = self
        next.store = current.store
        next.replaceScene = replace
        next.presentingController = current.presentingController
        scene = next
        latest = nil
        replace(next)
    }

    private func failed(_ error: Error) {
        readingRequired = true
        if (error as? CKError)?.code == .notAuthenticated {
            needsSignIn = true
            remote = nil
            finish(false)
            if let owner = disk.owner, owner != Self.guest, let scene = scene {
                if canReplace(scene) { switchAccount(to: Self.guest, archive: nil) }
                else { retryAfter(0.5) }
            }
            return
        }
        if let ck = error as? CKError, ck.code == .serverRecordChanged, conflicts < 3 {
            conflicts += 1
            sync()
            return
        }
        conflicts = 0
        finish(false)
        if let ck = error as? CKError, [.networkFailure, .networkUnavailable, .serviceUnavailable,
                                        .requestRateLimited, .zoneBusy].contains(ck.code) {
            retryAfter(max(30, ck.retryAfterSeconds ?? 0))
        }
    }

    private func retryAfter(_ delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.sync() }
        retry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
