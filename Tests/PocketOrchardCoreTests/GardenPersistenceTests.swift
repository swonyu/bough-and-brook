import Foundation
import XCTest
@testable import PocketOrchardCore

final class GardenPersistenceTests: XCTestCase {
    private func exampleSave(finished: Bool = false) -> GardenSave {
        let level = LevelCatalog.campaign[0]
        var game = GameState(level: level)
        let step = level.solution[0]
        _ = game.place(at: step.anchor, rotation: step.rotation)
        game.rotation = .west
        if finished { _ = game.finish() }
        return GardenSave(game: game, best: finished ? [level.id: game.harvest.score] : [:],
                          settings: GardenSettings(sound: false, haptics: true, reduceMotion: true),
                          welcomed: true, nextSeed: 42)
    }

    private func editingJSON(_ save: GardenSave, _ edit: (inout [String: Any]) throws -> Void) throws -> Data {
        let data = try JSONEncoder().encode(save)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        try edit(&json)
        return try JSONSerialization.data(withJSONObject: json)
    }

    private func editingLevel(_ edit: (inout [String: Any]) throws -> Void) throws -> Data {
        try editingJSON(exampleSave()) { json in
            var game = try XCTUnwrap(json["game"] as? [String: Any])
            var level = try XCTUnwrap(game["level"] as? [String: Any])
            try edit(&level)
            game["level"] = level
            json["game"] = game
        }
    }

    private func withStorage(_ body: (UserDefaults, GardenSaveStorage) throws -> Void) rethrows {
        let suite = "local.saleh.boughandbrook.coretests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults, GardenSaveStorage(defaults: defaults))
    }

    func testVersionOneRoundTripPreservesPartialAndFinishedState() throws {
        for finished in [false, true] {
            let original = exampleSave(finished: finished)
            // The synthesized v1 format used by the prior build remains readable.
            let existingData = try JSONEncoder().encode(original)
            let loaded = try GardenSaveCodec.decode(existingData)
            XCTAssertEqual(loaded, original)
            XCTAssertEqual(try GardenSaveCodec.decode(GardenSaveCodec.encode(loaded)), original)
        }
    }

    func testBoundarySeedsKeepExactBoardGuideAndProgressAcrossReload() throws {
        for seed in [UInt64(0), UInt64.max] {
            let level = LevelCatalog.seeded(seed: seed)
            XCTAssertEqual(level, LevelCatalog.seeded(seed: seed))
            XCTAssertTrue(level.hasValidSolution)
            var game = GameState(level: level)
            for step in level.solution {
                XCTAssertEqual(game.hint, .placement(step))
                XCTAssertEqual(game.place(at: step.anchor, rotation: step.rotation), .placed)
            }
            XCTAssertEqual(game.hint, .readyToHarvest)
            XCTAssertTrue(game.finish())
            XCTAssertGreaterThanOrEqual(game.harvest.score, level.goldTarget)
            let save = GardenSave(game: game, best: [level.id: game.harvest.score],
                                  welcomed: true, nextSeed: seed &+ 1)
            let restored = try GardenSaveCodec.decode(GardenSaveCodec.encode(save))
            XCTAssertEqual(restored, save)
            XCTAssertEqual(restored.game?.harvest, game.harvest)
            XCTAssertEqual(restored.nextSeed, seed &+ 1)
        }
    }

    func testCorruptValidJSONCannotSupplyEmptyIllegalOrExtremeHintCoordinates() throws {
        let badPaths: [[[String: Any]]] = [
            [],
            [["anchor": ["row": 2, "column": 2], "rotation": 0]],
            [["anchor": ["row": -1, "column": 0], "rotation": 3]],
            [["anchor": ["row": Int.max, "column": 0], "rotation": 0]],
            [["anchor": ["row": Int.min, "column": 0], "rotation": 2]]
        ]
        for path in badPaths {
            let data = try editingLevel { $0["solution"] = path }
            XCTAssertThrowsError(try GardenSaveCodec.decode(data))
        }
    }

    func testUnknownAndMismatchedLevelIdentitiesAreRejected() throws {
        for id in ["orchard-999", "orchard-2", "seed-01", "seed-18446744073709551616", "other"] {
            let data = try editingLevel { $0["id"] = id }
            XCTAssertThrowsError(try GardenSaveCodec.decode(data), id)
        }
        XCTAssertThrowsError(try GardenSaveCodec.decode(editingLevel { $0["target"] = 1 }))
        XCTAssertThrowsError(try GardenSaveCodec.decode(editingLevel { $0["size"] = 6 }))
    }

    func testIncompatibleVersionsAreRejectedBeforeUse() throws {
        for version in [-1, 0, 2, Int.max] {
            var save = exampleSave()
            save.version = version
            XCTAssertThrowsError(try GardenSaveCodec.decode(JSONEncoder().encode(save))) { error in
                XCTAssertEqual(error as? GardenPersistenceError, .incompatibleVersion(version))
            }
        }
    }

    func testImpossibleOrUnknownBestScoresCannotUnlockProgress() throws {
        let level = LevelCatalog.campaign[0]
        for score in [-1, 0, level.target - 1, level.scoreUpperBound + 1, Int.max] {
            var save = exampleSave()
            save.best[level.id] = score
            XCTAssertThrowsError(try GardenSaveCodec.decode(JSONEncoder().encode(save)))
        }
        var unknown = exampleSave()
        unknown.best["unknown-orchard"] = 2
        XCTAssertThrowsError(try GardenSaveCodec.decode(JSONEncoder().encode(unknown)))
    }

    func testGenuineBetterThanGuideHarvestRemainsValid() throws {
        let level = LevelCatalog.campaign[3]
        var game = GameState(level: level)
        for step in [Placement(1, 2, .north), Placement(1, 1, .north), Placement(1, 3, .north)] {
            XCTAssertEqual(game.place(at: step.anchor, rotation: step.rotation), .placed)
        }
        XCTAssertTrue(game.finish())
        XCTAssertGreaterThan(game.harvest.score, level.goldTarget)
        XCTAssertLessThanOrEqual(game.harvest.score, level.scoreUpperBound)
        let save = GardenSave(game: game, best: [level.id: game.harvest.score], welcomed: true)
        XCTAssertEqual(try GardenSaveCodec.decode(GardenSaveCodec.encode(save)), save)
    }

    func testFinishedHarvestRequiresMatchingRecordedProgress() throws {
        var save = exampleSave(finished: true)
        save.best.removeAll()
        XCTAssertThrowsError(try GardenSaveCodec.decode(JSONEncoder().encode(save)))
        save = exampleSave()
        save.welcomed = false
        XCTAssertThrowsError(try GardenSaveCodec.decode(JSONEncoder().encode(save)))
    }

    func testCorruptionProtectsPrimaryUntilDeliberateNewOrchard() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = Data("first damaged save".utf8)
            defaults.set(original, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            XCTAssertTrue(storage.recoveryPending)
            XCTAssertEqual(defaults.data(forKey: key), original)
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), original)
            XCTAssertThrowsError(try storage.save(exampleSave()))
            XCTAssertEqual(defaults.data(forKey: key), original)
            try storage.startNewOrchard(exampleSave())
            XCTAssertFalse(storage.recoveryPending)
            XCTAssertEqual(storage.load(), .loaded(exampleSave()))
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), original)
        }
    }

    func testLaterCorruptionCannotReplaceFirstRecoveryCopyAndResetRemovesBoth() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let first = Data("first damaged save".utf8)
            let later = Data("later damaged save".utf8)
            defaults.set(first, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            try storage.startNewOrchard(exampleSave())
            defaults.set(later, forKey: key)
            let relaunched = GardenSaveStorage(defaults: defaults)
            XCTAssertEqual(relaunched.load(), .recoveryRequired)
            XCTAssertEqual(defaults.data(forKey: key), later)
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), first)
            relaunched.reset()
            XCTAssertFalse(relaunched.recoveryPending)
            XCTAssertNil(defaults.object(forKey: key))
            XCTAssertNil(defaults.object(forKey: key + ".recovery"))
            XCTAssertEqual(relaunched.load(), .empty)
        }
    }

    func testInvalidNewOrchardDoesNotDiscardRecoveryOrOriginal() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = Data("unreadable orchard".utf8)
            defaults.set(original, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            var replacement = exampleSave()
            replacement.version = 2
            XCTAssertThrowsError(try storage.startNewOrchard(replacement))
            XCTAssertTrue(storage.recoveryPending)
            XCTAssertEqual(defaults.data(forKey: key), original)
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), original)
        }
    }

    func testNonDataValueIsPreservedAsDamagedSave() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            defaults.set("wrong storage type", forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            XCTAssertEqual(defaults.string(forKey: key), "wrong storage type")
            XCTAssertEqual(defaults.string(forKey: key + ".recovery"), "wrong storage type")
            XCTAssertThrowsError(try storage.save(exampleSave()))
        }
    }

    func testValidatedPersistencePreservesPreviousSaveWhenReplacementIsInvalid() throws {
        try withStorage { defaults, storage in
            XCTAssertEqual(storage.load(), .empty)
            try storage.save(exampleSave())
            let original = defaults.data(forKey: GardenSaveStorage.defaultKey)
            var invalid = exampleSave()
            invalid.best["orchard-1"] = Int.max
            XCTAssertThrowsError(try storage.save(invalid))
            XCTAssertEqual(defaults.data(forKey: GardenSaveStorage.defaultKey), original)
        }
    }

    func testSettingsAndNextSeedSurviveFreshStorageInstance() throws {
        try withStorage { defaults, storage in
            let save = GardenSave(settings: GardenSettings(sound: false, haptics: false, reduceMotion: true),
                                  nextSeed: UInt64.max)
            try storage.save(save)
            let relaunched = GardenSaveStorage(defaults: defaults)
            XCTAssertEqual(relaunched.load(), .loaded(save))
        }
    }
}
