import Foundation

public struct GardenSettings: Codable, Equatable, Sendable {
    public var sound = true
    public var haptics = true
    public var reduceMotion = false
    public init(sound: Bool = true, haptics: Bool = true, reduceMotion: Bool = false) {
        self.sound = sound; self.haptics = haptics; self.reduceMotion = reduceMotion
    }
}

/// Version 1 preserves the existing on-device JSON format. Any future change
/// to campaign definitions or seeded generation must supply an explicit migration.
public struct GardenSave: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var game: GameState?
    public var best: [String: Int]
    public var settings: GardenSettings
    public var welcomed: Bool
    public var nextSeed: UInt64

    public init(version: Int = GardenSave.currentVersion, game: GameState? = nil,
                best: [String: Int] = [:], settings: GardenSettings = GardenSettings(),
                welcomed: Bool = false, nextSeed: UInt64 = 1) {
        self.version = version; self.game = game; self.best = best
        self.settings = settings; self.welcomed = welcomed; self.nextSeed = nextSeed
    }
}

public enum GardenPersistenceError: Error, Equatable {
    case incompatibleVersion(Int)
    case unknownLevel(String)
    case modifiedLevel(String)
    case invalidProgress
    case invalidGame
    case invalidStorageType
    case recoveryPending
    case writeFailed
    case recoveryCopyFailed
    case storageChanged
}

public enum GardenSaveCodec {
    public static func decode(_ data: Data) throws -> GardenSave {
        let save = try JSONDecoder().decode(GardenSave.self, from: data)
        try validate(save)
        return save
    }

    public static func encode(_ save: GardenSave) throws -> Data {
        try validate(save)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(save)
    }

    public static func validate(_ save: GardenSave) throws {
        guard save.version == GardenSave.currentVersion else {
            throw GardenPersistenceError.incompatibleVersion(save.version)
        }
        guard save.welcomed || (save.game == nil && save.best.isEmpty) else {
            throw GardenPersistenceError.invalidProgress
        }
        if let game = save.game {
            guard game.isValid else { throw GardenPersistenceError.invalidGame }
            guard let canonical = canonicalLevel(for: game.level.id) else {
                throw GardenPersistenceError.unknownLevel(game.level.id)
            }
            // Compare before inspecting the saved hint coordinates. A damaged
            // embedded level must never become executable guide content.
            guard game.level == canonical, canonical.hasValidSolution else {
                throw GardenPersistenceError.modifiedLevel(game.level.id)
            }
            if game.finished && (save.best[game.level.id] ?? 0) < game.harvest.score {
                throw GardenPersistenceError.invalidProgress
            }
        }
        for (id, score) in save.best {
            guard let level = canonicalLevel(for: id) else {
                throw GardenPersistenceError.unknownLevel(id)
            }
            guard score >= level.target, score <= level.scoreUpperBound else {
                throw GardenPersistenceError.invalidProgress
            }
        }
    }

    private static func canonicalLevel(for id: String) -> Level? {
        if let level = LevelCatalog.level(id: id) { return level }
        guard id.hasPrefix("seed-"), let seed = UInt64(id.dropFirst(5)),
              id == "seed-\(seed)" else { return nil }
        return LevelCatalog.seeded(seed: seed)
    }
}

public enum GardenLoadResult: Equatable {
    case empty
    case loaded(GardenSave)
    case recoveryRequired
}

/// Small, injectable adapter shared by the app and persistence tests.
/// It never overwrites an unresolved primary save during routine persistence.
public final class GardenSaveStorage {
    public static let defaultKey = "bough-and-brook.save.v1"
    public static let maximumRecoveryCopies = 8
    private let defaults: UserDefaults
    private let key: String
    public private(set) var recoveryPending = false
    private var recoveryKey: String { key + ".recovery" }
    private var recoveryKeys: [String] {
        (0..<Self.maximumRecoveryCopies).map { $0 == 0 ? recoveryKey : recoveryKey + ".\($0 + 1)" }
    }
    private var observedPrimary: Any?
    private var hasLoaded = false
    public var requiresReload: Bool {
        hasLoaded && !valuesMatch(defaults.object(forKey: key), observedPrimary)
    }

    public init(defaults: UserDefaults, key: String = GardenSaveStorage.defaultKey) {
        self.defaults = defaults; self.key = key
    }

    public func load() -> GardenLoadResult {
        observedPrimary = defaults.object(forKey: key)
        hasLoaded = true
        guard let original = observedPrimary else {
            recoveryPending = false
            return .empty
        }
        do {
            guard let data = original as? Data else {
                throw GardenPersistenceError.invalidStorageType
            }
            let save = try GardenSaveCodec.decode(data)
            recoveryPending = false
            return .loaded(save)
        } catch {
            // Preserve every distinct damaged original within a fixed bound.
            // If no verified slot is available, the primary remains protected
            // and an explicit replacement will fail instead of discarding it.
            try? preserveRecoveryCopy(original)
            recoveryPending = true
            return .recoveryRequired
        }
    }

    public func save(_ save: GardenSave) throws {
        if !hasLoaded { _ = load() }
        guard !recoveryPending else { throw GardenPersistenceError.recoveryPending }
        let data = try GardenSaveCodec.encode(save)
        try requireUnchangedPrimary()
        try writeVerified(data)
    }

    /// Only a deliberate new-orchard action may replace an unresolved primary.
    /// Encode first so a bad replacement leaves both original copies intact.
    public func startNewOrchard(_ save: GardenSave) throws {
        let data = try GardenSaveCodec.encode(save)
        if !hasLoaded { _ = load() }
        try requireUnchangedPrimary()
        if recoveryPending, let original = observedPrimary {
            try preserveRecoveryCopy(original)
        }
        try writeVerified(data)
        recoveryPending = false
    }

    @discardableResult public func reset() -> Bool {
        if !hasLoaded { _ = load() }
        guard valuesMatch(defaults.object(forKey: key), observedPrimary) else { return false }
        defaults.removeObject(forKey: key)
        for recovery in recoveryKeys { defaults.removeObject(forKey: recovery) }
        observedPrimary = defaults.object(forKey: key)
        let cleared = observedPrimary == nil && recoveryKeys.allSatisfy { defaults.object(forKey: $0) == nil }
        recoveryPending = !cleared
        return cleared
    }

    private func requireUnchangedPrimary() throws {
        // Detect a save restored, removed or replaced since this session last
        // loaded/wrote it. This guard does not claim cross-process atomicity.
        guard valuesMatch(defaults.object(forKey: key), observedPrimary) else {
            throw GardenPersistenceError.storageChanged
        }
    }

    private func preserveRecoveryCopy(_ original: Any) throws {
        if recoveryKeys.contains(where: { valuesMatch(defaults.object(forKey: $0), original) }) { return }
        guard let available = recoveryKeys.first(where: { defaults.object(forKey: $0) == nil }) else {
            throw GardenPersistenceError.recoveryCopyFailed
        }
        defaults.set(original, forKey: available)
        guard valuesMatch(defaults.object(forKey: available), original) else {
            throw GardenPersistenceError.recoveryCopyFailed
        }
    }

    private func writeVerified(_ data: Data) throws {
        defaults.set(data, forKey: key)
        guard defaults.data(forKey: key) == data else {
            throw GardenPersistenceError.writeFailed
        }
        // Readback confirms the adapter accepted these bytes, not physical
        // durability after a power loss. Keep device lifecycle QA separate.
        observedPrimary = data
    }

    private func valuesMatch(_ first: Any?, _ second: Any?) -> Bool {
        switch (first, second) {
        case (nil, nil): return true
        case (let first as NSObject, let second as NSObject): return first.isEqual(second)
        default: return false
        }
    }
}
