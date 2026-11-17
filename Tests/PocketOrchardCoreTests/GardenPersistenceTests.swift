import Foundation
import XCTest
@testable import PocketOrchardCore

final class GardenPersistenceTests: XCTestCase {
    private final class FailingDefaults: UserDefaults, @unchecked Sendable {
        var rejectedWrites: Set<String> = []
        var rejectedRemovals: Set<String> = []
        override func set(_ value: Any?, forKey defaultName: String) {
            if !rejectedWrites.contains(defaultName) { super.set(value, forKey: defaultName) }
        }
        override func removeObject(forKey defaultName: String) {
            if !rejectedRemovals.contains(defaultName) { super.removeObject(forKey: defaultName) }
        }
    }

    private func withFailingStorage(_ body: (FailingDefaults, GardenSaveStorage) throws -> Void) rethrows {
        let suite = "local.saleh.boughandbrook.failures." + UUID().uuidString
        let defaults = FailingDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults, GardenSaveStorage(defaults: defaults))
    }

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

    func testDroppedSaveIsReportedAndRetryPreservesTheLastVerifiedGarden() throws {
        try withFailingStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let first = exampleSave()
            try storage.save(first)
            var next = first
            next.nextSeed = 101
            defaults.rejectedWrites = [key]
            XCTAssertThrowsError(try storage.save(next))
            XCTAssertEqual(storage.load(), .loaded(first))
            defaults.rejectedWrites = []
            try storage.save(next)
            XCTAssertEqual(GardenSaveStorage(defaults: defaults).load(), .loaded(next))
        }
    }

    func testRejectedRecoveryCopyNeverAllowsTheOnlyOriginalToBeReplaced() throws {
        try withFailingStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = Data("only remaining orchard".utf8)
            defaults.set(original, forKey: key)
            defaults.rejectedWrites = [key + ".recovery"]
            XCTAssertEqual(storage.load(), .recoveryRequired)
            XCTAssertThrowsError(try storage.startNewOrchard(exampleSave()))
            XCTAssertTrue(storage.recoveryPending)
            XCTAssertEqual(defaults.data(forKey: key), original)
            XCTAssertNil(defaults.object(forKey: key + ".recovery"))
            defaults.rejectedWrites = []
            try storage.startNewOrchard(exampleSave())
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), original)
            XCTAssertEqual(storage.load(), .loaded(exampleSave()))
        }
    }

    func testDroppedNewOrchardWriteKeepsRecoveryPendingAndOriginalBytes() throws {
        try withFailingStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = Data("protected original".utf8)
            defaults.set(original, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            defaults.rejectedWrites = [key]
            XCTAssertThrowsError(try storage.startNewOrchard(exampleSave()))
            XCTAssertTrue(storage.recoveryPending)
            XCTAssertEqual(defaults.data(forKey: key), original)
            XCTAssertEqual(defaults.data(forKey: key + ".recovery"), original)
        }
    }

    func testOlderSessionCannotOverwriteARecentlySavedOrchard() throws {
        try withStorage { defaults, older in
            let first = exampleSave()
            try older.save(first)
            let newer = GardenSaveStorage(defaults: defaults)
            XCTAssertEqual(newer.load(), .loaded(first))
            var later = first
            later.nextSeed = 600
            try newer.save(later)
            XCTAssertThrowsError(try older.save(first))
            XCTAssertThrowsError(try older.startNewOrchard(first))
            XCTAssertEqual(newer.load(), .loaded(later))
        }
    }

    func testSaveRestoredAfterEmptyLoadIsNotOverwritten() throws {
        try withStorage { defaults, storage in
            XCTAssertEqual(storage.load(), .empty)
            let restored = exampleSave()
            let bytes = try GardenSaveCodec.encode(restored)
            defaults.set(bytes, forKey: GardenSaveStorage.defaultKey)
            XCTAssertThrowsError(try storage.save(GardenSave()))
            XCTAssertThrowsError(try storage.startNewOrchard(GardenSave()))
            XCTAssertEqual(defaults.data(forKey: GardenSaveStorage.defaultKey), bytes)
        }
    }

    func testRemovedSaveIsNotResurrectedByAnOlderSession() throws {
        try withStorage { defaults, storage in
            try storage.save(exampleSave())
            defaults.removeObject(forKey: GardenSaveStorage.defaultKey)
            XCTAssertThrowsError(try storage.save(exampleSave()))
            XCTAssertNil(defaults.object(forKey: GardenSaveStorage.defaultKey))
        }
    }

    func testRejectedResetDoesNotAllowRoutineSavingToReplaceTheRetainedOriginal() throws {
        try withFailingStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = Data("retained recovery".utf8)
            defaults.set(original, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            defaults.rejectedRemovals = [key, key + ".recovery"]
            XCTAssertFalse(storage.reset())
            XCTAssertTrue(storage.recoveryPending)
            XCTAssertThrowsError(try storage.save(exampleSave()))
            XCTAssertEqual(defaults.data(forKey: key), original)
            defaults.rejectedRemovals = []
            XCTAssertTrue(storage.reset())
            XCTAssertEqual(storage.load(), .empty)
            XCTAssertNil(defaults.object(forKey: key + ".recovery"))
        }
    }

    func testEveryDistinctDamagedOriginalIsProtectedBeforeReplacement() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let first = Data("first unique original".utf8)
            let second = Data("second unique original".utf8)
            defaults.set(first, forKey: key)
            XCTAssertEqual(storage.load(), .recoveryRequired)
            try storage.startNewOrchard(exampleSave())
            defaults.set(second, forKey: key)
            let reopened = GardenSaveStorage(defaults: defaults)
            XCTAssertEqual(reopened.load(), .recoveryRequired)
            try reopened.startNewOrchard(exampleSave())
            let copies = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix(key + ".recovery") }.values
            XCTAssertTrue(copies.contains { ($0 as? Data) == first })
            XCTAssertTrue(copies.contains { ($0 as? Data) == second })
            XCTAssertEqual(copies.count, 2)
        }
    }

    func testFullRecoveryStorageBlocksReplacementAndResetRemovesAllCopies() throws {
        try withStorage { defaults, _ in
            let key = GardenSaveStorage.defaultKey
            for index in 0..<GardenSaveStorage.maximumRecoveryCopies {
                defaults.set(Data("damaged \(index)".utf8), forKey: key)
                let storage = GardenSaveStorage(defaults: defaults)
                XCTAssertEqual(storage.load(), .recoveryRequired)
                try storage.startNewOrchard(exampleSave())
            }
            let lastOriginal = Data("one more original".utf8)
            defaults.set(lastOriginal, forKey: key)
            let blocked = GardenSaveStorage(defaults: defaults)
            XCTAssertEqual(blocked.load(), .recoveryRequired)
            XCTAssertThrowsError(try blocked.startNewOrchard(exampleSave()))
            XCTAssertEqual(defaults.data(forKey: key), lastOriginal)
            XCTAssertEqual(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix(key + ".recovery") }.count,
                           GardenSaveStorage.maximumRecoveryCopies)
            XCTAssertTrue(blocked.reset())
            XCTAssertFalse(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(key) })
            try blocked.startNewOrchard(exampleSave())
        }
    }

    func testRepeatedLoadsReuseVerifiedRecoveryAndPreserveWrongStorageTypes() throws {
        try withStorage { defaults, storage in
            let key = GardenSaveStorage.defaultKey
            let original = "unexpected string value"
            defaults.set(original, forKey: key)
            for _ in 0..<12 { XCTAssertEqual(storage.load(), .recoveryRequired) }
            XCTAssertEqual(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix(key + ".recovery") }.count, 1)
            try storage.startNewOrchard(exampleSave())
            XCTAssertEqual(defaults.string(forKey: key + ".recovery"), original)
        }
    }
}
