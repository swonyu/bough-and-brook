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
    private let defaults: UserDefaults
    private let key: String
    public private(set) var recoveryPending = false
    private var recoveryKey: String { key + ".recovery" }

    public init(defaults: UserDefaults, key: String = GardenSaveStorage.defaultKey) {
        self.defaults = defaults; self.key = key
    }

    public func load() -> GardenLoadResult {
        guard let original = defaults.object(forKey: key) else {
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
            // Keep the first recovery copy until the player explicitly resets.
            // A later bad save must not silently replace the retained original.
            if defaults.object(forKey: recoveryKey) == nil {
                defaults.set(original, forKey: recoveryKey)
            }
            recoveryPending = true
            return .recoveryRequired
        }
    }

    public func save(_ save: GardenSave) throws {
        guard !recoveryPending else { throw GardenPersistenceError.recoveryPending }
        defaults.set(try GardenSaveCodec.encode(save), forKey: key)
    }

    /// Only a deliberate new-orchard action may replace an unresolved primary.
    /// Encode first so a bad replacement leaves both original copies intact.
    public func startNewOrchard(_ save: GardenSave) throws {
        let data = try GardenSaveCodec.encode(save)
        defaults.set(data, forKey: key)
        recoveryPending = false
    }

    public func reset() {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: recoveryKey)
        recoveryPending = false
    }
}
