//
//  SaveUtility.swift
//  Gravity Putt
//

import Foundation

/// Keep the original local file for migration. Once iCloud identifies the
/// player, a different account must never inherit or upload this player's file.
final class SaveUtility {
    private static let saveQueue = DispatchQueue(label: "com.andrewfinke.save", qos: .utility)
    private static let ownerKey = "courseSaveOwner"
    private let defaults: UserDefaults
    private let directory: URL
    private(set) var owner: String?

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        owner = defaults.string(forKey: Self.ownerKey)
        if let directory = directory {
            self.directory = directory
        } else {
            #if os(macOS)
            self.directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Gravity Putt", isDirectory: true)
            #else
            self.directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            #endif
        }
    }

    private func name(for owner: String?) -> String {
        guard let owner = owner else { return "scene_data" }
        let id = Data(owner.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        return "scene_data." + id
    }

    static func loadScene() -> GameScene {
        guard Debugging.isLoadingOn else { return GameScene() }
        let disk = SaveUtility()
        let scene = disk.read() ?? GameScene()
        scene.cloudSave = CloudSave(disk: disk)
        return scene
    }

    func read() -> GameScene? { read(owner: owner) }

    func read(owner: String?) -> GameScene? { try? readValidated(owner: owner) }

    /// Account switching must distinguish an empty slot from a damaged save.
    func readValidated(owner: String?) throws -> GameScene? {
        let name = name(for: owner)
        let data: Data?
        #if os(tvOS)
        data = defaults.data(forKey: owner == nil ? "data" : name)
        #else
        let file = directory.appendingPathComponent(name)
        data = try Self.saveQueue.sync {
            do { return try Data(contentsOf: file) }
            catch let error as CocoaError where error.code == .fileReadNoSuchFile { return nil }
        }
        #endif
        guard let data = data else { return nil }
        return try JSONDecoder().decode(GameScene.self, from: data)
    }

    // Stage a newly selected account before redirecting future saves to it.
    func select(owner: String, data: Data) throws {
        try write(data, for: owner, immediately: true)
        self.owner = owner
        defaults.set(owner, forKey: Self.ownerKey)
    }

    @discardableResult
    static func save(scene: GameScene, immediately: Bool = false) -> Bool {
        guard let sync = scene.cloudSave else { return false }
        do {
            let archive = try CourseArchive(scene: scene)
            return sync.save(archive, scene: scene, immediately: immediately)
        } catch {
            print("Unable to encode Gravity Putt: \(error.localizedDescription)")
            return false
        }
    }

    func write(_ data: Data, immediately: Bool) throws {
        try write(data, for: owner, immediately: immediately)
    }

    private func write(_ data: Data, for owner: String?, immediately: Bool) throws {
        let name = name(for: owner)
        #if os(tvOS)
        defaults.set(data, forKey: owner == nil ? "data" : name)
        #else
        let file = directory.appendingPathComponent(name)
        let write = { [directory] in
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        }
        if immediately {
            try Self.saveQueue.sync(execute: write)
        } else {
            Self.saveQueue.async {
                do { try write() }
                catch { print("Unable to save Gravity Putt: \(error.localizedDescription)") }
            }
        }
        #endif
    }

    static func finishPendingWrites() {
        saveQueue.sync {}
    }
}
