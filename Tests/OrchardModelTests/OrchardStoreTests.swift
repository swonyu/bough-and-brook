import Foundation
import XCTest
import PocketOrchardCore
@testable import OrchardModel

@MainActor final class OrchardStoreTests: XCTestCase {
    private final class FailingDefaults: UserDefaults, @unchecked Sendable {
        var rejectWrites = false
        var rejectRemoval = false
        override func set(_ value: Any?, forKey defaultName: String) {
            if !rejectWrites { super.set(value, forKey: defaultName) }
        }
        override func removeObject(forKey defaultName: String) {
            if !rejectRemoval { super.removeObject(forKey: defaultName) }
        }
    }

    private func withStore(_ body: (FailingDefaults, OrchardStore) throws -> Void) rethrows {
        let suite = "local.saleh.boughandbrook.modeltests." + UUID().uuidString
        let defaults = FailingDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults, OrchardStore(defaults: defaults, arguments: []))
    }

    func testFirstOrchardFailureKeepsWelcomeAndAllowsRetry() async throws {
        try withStore { defaults, store in
            defaults.rejectWrites = true
            XCTAssertFalse(store.start(LevelCatalog.levels[0]))
            XCTAssertFalse(store.welcomed)
            XCTAssertNil(store.game)
            XCTAssertNotNil(store.saveNotice)
            defaults.rejectWrites = false
            XCTAssertTrue(store.start(LevelCatalog.levels[0]))
            XCTAssertTrue(store.welcomed)
            XCTAssertEqual(store.game?.level.id, LevelCatalog.levels[0].id)
            XCTAssertNil(store.saveNotice)
            XCTAssertEqual(try GardenSaveCodec.decode(XCTUnwrap(defaults.data(forKey: GardenSaveStorage.defaultKey))).game,
                           store.game)
        }
    }

    func testFailedSeededTransitionDoesNotChangeGardenOrConsumeSeed() async throws {
        try withStore { defaults, store in
            XCTAssertTrue(store.start(LevelCatalog.seeded(seed: 7)))
            let previousGame = store.game
            let previousBytes = defaults.data(forKey: GardenSaveStorage.defaultKey)
            XCTAssertEqual(store.nextSeed, 8)
            defaults.rejectWrites = true
            XCTAssertFalse(store.start(LevelCatalog.seeded(seed: store.nextSeed)))
            XCTAssertEqual(store.game, previousGame)
            XCTAssertEqual(store.nextSeed, 8)
            XCTAssertEqual(defaults.data(forKey: GardenSaveStorage.defaultKey), previousBytes)
            defaults.rejectWrites = false
            XCTAssertTrue(store.start(LevelCatalog.seeded(seed: store.nextSeed)))
            let restored = try GardenSaveCodec.decode(XCTUnwrap(defaults.data(forKey: GardenSaveStorage.defaultKey)))
            XCTAssertEqual(restored.game?.level.id, "seed-8")
            XCTAssertEqual(restored.nextSeed, 9)
        }
    }

    func testSaveNoticeSurvivesAlertDismissalAndClearsOnlyAfterVerifiedRetry() async throws {
        withStore { defaults, store in
            XCTAssertTrue(store.start(LevelCatalog.levels[0]))
            defaults.rejectWrites = true
            store.settings.sound = false
            XCTAssertNotNil(store.saveIssue)
            store.saveIssue = nil
            XCTAssertNotNil(store.saveNotice)
            XCTAssertTrue(store.canRetrySaving)
            store.persist()
            XCTAssertNil(store.saveIssue)
            XCTAssertNotNil(store.saveNotice)
            defaults.rejectWrites = false
            store.persist()
            XCTAssertNil(store.saveNotice)
            XCTAssertNil(store.saveIssue)
            defaults.rejectWrites = true
            store.settings.sound = true
            XCTAssertNotNil(store.saveIssue)
        }
    }

    func testConflictLeavesNewerSaveUntouchedAndRequiresReload() async throws {
        withStore { defaults, older in
            XCTAssertTrue(older.start(LevelCatalog.levels[0]))
            let newer = OrchardStore(defaults: defaults, arguments: [])
            XCTAssertTrue(newer.start(LevelCatalog.seeded(seed: 45)))
            let bytes = defaults.data(forKey: GardenSaveStorage.defaultKey)
            older.persist()
            XCTAssertTrue(older.saveNeedsReload)
            XCTAssertFalse(older.canRetrySaving)
            XCTAssertEqual(defaults.data(forKey: GardenSaveStorage.defaultKey), bytes)
            let reopened = OrchardStore(defaults: defaults, arguments: [])
            XCTAssertEqual(reopened.game?.level.id, "seed-45")
            XCTAssertNil(reopened.saveNotice)
        }
    }

    func testResetFromAnOlderSessionExplainsTheConflictAndKeepsNewerProgress() async throws {
        withStore { defaults, older in
            XCTAssertTrue(older.start(LevelCatalog.levels[0]))
            let newer = OrchardStore(defaults: defaults, arguments: [])
            XCTAssertTrue(newer.start(LevelCatalog.seeded(seed: 321)))
            let bytes = defaults.data(forKey: GardenSaveStorage.defaultKey)
            XCTAssertFalse(older.resetAllProgress())
            XCTAssertTrue(older.saveNeedsReload)
            XCTAssertFalse(older.canRetrySaving)
            XCTAssertTrue(older.saveNotice?.contains("Reopen") == true)
            XCTAssertEqual(defaults.data(forKey: GardenSaveStorage.defaultKey), bytes)
        }
    }

    func testResetFailureRetainsVisibleGardenAndSuccessfulRetryRemovesAllProgress() async throws {
        withStore { defaults, store in
            XCTAssertTrue(store.start(LevelCatalog.levels[0]))
            let game = store.game
            defaults.rejectRemoval = true
            XCTAssertFalse(store.resetAllProgress())
            XCTAssertEqual(store.game, game)
            XCTAssertTrue(store.welcomed)
            XCTAssertNotNil(store.saveNotice)
            defaults.rejectRemoval = false
            XCTAssertTrue(store.resetAllProgress())
            XCTAssertNil(store.game)
            XCTAssertFalse(store.welcomed)
            XCTAssertTrue(store.best.isEmpty)
            XCTAssertNil(store.saveNotice)
            XCTAssertNil(defaults.object(forKey: GardenSaveStorage.defaultKey))
        }
    }
}
