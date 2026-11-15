import XCTest
@testable import PocketOrchardCore

final class OrchardEngineTests: XCTestCase {
    private func level(fixed: [FixedCell] = [], deck: [Plot] = [Plot(.tree,.sun)], target: Int = 2) -> Level {
        Level(id: "test", title: "Test", chapterIndex: 0, subtitle: "", size: 5, fixedCells: fixed, deck: deck, target: target, silverTarget: target, goldTarget: target, solution: [])
    }
    func testRotationHasFourDistinctOffsetsAndReturnsToBeginning() {
        var r = Rotation.east
        var seconds = Set<Position>()
        for _ in 0..<4 { seconds.insert(Placement(anchor: Position(2,2), rotation: r).second); r = r.next }
        XCTAssertEqual(seconds, Set([Position(2,3),Position(3,2),Position(2,1),Position(1,2)]))
        XCTAssertEqual(r, .east)
    }
    func testRejectsOffBoardOccupiedAndExhaustedWithoutSpendingMoves() {
        var game = GameState(level: level(fixed: [FixedCell(2,2,.water)]))
        XCTAssertEqual(game.place(at: Position(4,4)), .outOfBounds)
        XCTAssertEqual(game.place(at: Position(-1,0)), .outOfBounds)
        XCTAssertEqual(game.place(at: Position(2,1)), .occupied)
        XCTAssertEqual(game.moveCount, 0)
        XCTAssertEqual(game.place(at: Position(2,3), rotation: .north), .placed)
        XCTAssertEqual(game.place(at: Position(0,0)), .noPlotsRemaining)
        XCTAssertEqual(game.moveCount, 1)
    }
    func testTreeNeedsBothSunAndWaterAndNeitherReachesDiagonally() {
        let dry = GameState(level: level(fixed: [FixedCell(2,2,.tree),FixedCell(2,3,.sun),FixedCell(1,1,.water)]))
        XCTAssertEqual(dry.harvest.score, 0)
        XCTAssertEqual(dry.harvest.trees[Position(2,2)]?.watered, false)
        let dark = GameState(level: level(fixed: [FixedCell(2,2,.tree),FixedCell(2,3,.water),FixedCell(1,1,.sun)]))
        XCTAssertEqual(dark.harvest.score, 0)
        XCTAssertEqual(dark.harvest.trees[Position(2,2)]?.sunlit, false)
        let ready = GameState(level: level(fixed: [FixedCell(2,2,.tree),FixedCell(2,3,.water),FixedCell(1,2,.sun)]))
        XCTAssertEqual(ready.harvest.score, 2)
    }
    func testWaterTraversesConnectedTreesIncludingUnlitIntermediary() {
        let game = GameState(level: level(fixed: [FixedCell(2,0,.water),FixedCell(2,1,.tree),FixedCell(2,2,.tree),FixedCell(2,3,.tree),FixedCell(1,3,.sun)]))
        XCTAssertEqual(game.harvest.productiveTrees, 1)
        XCTAssertEqual(game.harvest.trees[Position(2,3)]?.watered, true)
        XCTAssertEqual(game.harvest.trees[Position(2,1)]?.productive, false)
        XCTAssertEqual(game.harvest.score, 2)
    }
    func testDisconnectedTreesDoNotBorrowWater() {
        let game = GameState(level: level(fixed: [FixedCell(2,0,.water),FixedCell(2,1,.tree),FixedCell(2,3,.tree),FixedCell(1,1,.sun),FixedCell(1,3,.sun)]))
        XCTAssertEqual(game.harvest.productiveTrees, 1)
        XCTAssertEqual(game.harvest.trees[Position(2,3)]?.watered, false)
    }
    func testEachProductiveLinkCountedOnceAndFlowersCanHelpBothNeighbors() {
        let game = GameState(level: level(fixed: [FixedCell(2,1,.tree),FixedCell(2,2,.tree),FixedCell(3,1,.tree),FixedCell(3,2,.tree),FixedCell(1,1,.sun),FixedCell(1,2,.sun),FixedCell(3,0,.sun),FixedCell(3,3,.sun),FixedCell(2,0,.water),FixedCell(4,1,.flower),FixedCell(4,2,.flower)]))
        XCTAssertEqual(game.harvest.productiveTrees, 4)
        XCTAssertEqual(game.harvest.fruit, 8)
        XCTAssertEqual(game.harvest.chainBonus, 4)
        XCTAssertEqual(game.harvest.flowerBonus, 2)
        XCTAssertEqual(game.harvest.score, 14)
    }
    func testOneFlowerCanBoostMultipleTreesButNeverAnUnproductiveTree() {
        let fixed: [FixedCell] = [FixedCell(2,2,.flower),FixedCell(2,1,.tree),FixedCell(1,2,.tree),FixedCell(2,3,.tree),FixedCell(2,0,.water),FixedCell(0,2,.water),FixedCell(3,1,.sun),FixedCell(1,3,.sun)]
        let game = GameState(level: level(fixed: fixed))
        XCTAssertEqual(game.harvest.productiveTrees, 2)
        XCTAssertEqual(game.harvest.flowerBonus, 2)
        XCTAssertEqual(game.harvest.chainBonus, 0)
        XCTAssertEqual(game.harvest.score, 6)
        XCTAssertEqual(game.harvest.trees[Position(2,3)]?.productive, false)
    }
    func testUndoResetAndSuccessfulFinish() {
        var game = GameState(level: level(fixed: [FixedCell(2,2,.water)]))
        XCTAssertFalse(game.finish())
        XCTAssertFalse(game.undo())
        XCTAssertEqual(game.place(at: Position(2,3), rotation: .north), .placed)
        XCTAssertTrue(game.canHarvest)
        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.moveCount, 0)
        XCTAssertEqual(game.harvest.score, 0)
        _ = game.place(at: Position(2,3), rotation: .north)
        XCTAssertTrue(game.finish())
        XCTAssertTrue(game.isWon)
        XCTAssertEqual(game.place(at: Position(0,0)), .alreadyHarvested)
        XCTAssertFalse(game.undo())
        game.reset()
        XCTAssertFalse(game.finished)
        XCTAssertEqual(game.remainingMoves, 1)
        XCTAssertEqual(game.rotation, .east)
    }
    func testCanWinBeforeDeckIsExhausted() {
        var game = GameState(level: level(fixed: [FixedCell(2,2,.water)], deck: [Plot(.tree,.sun),Plot(.tree,.water)]))
        _ = game.place(at: Position(2,3), rotation: .north)
        XCTAssertTrue(game.finish())
        XCTAssertEqual(game.remainingMoves, 1)
        XCTAssertTrue(game.isWon)
    }
    func testFailureAllowsUndoAndRetry() {
        var game = GameState(level: level())
        _ = game.place(at: Position(0,0))
        XCTAssertTrue(game.isOutOfMoves)
        XCTAssertFalse(game.finish())
        XCTAssertTrue(game.undo())
        XCTAssertFalse(game.isOutOfMoves)
    }
    func testCodableRoundTripPreservesPartlyPlayedAndFinishedGames() throws {
        for finished in [false,true] {
            var game = GameState(level: level(fixed: [FixedCell(2,2,.water)]))
            game.rotation = .north
            _ = game.place(at: Position(2,3))
            if finished { _ = game.finish() }
            let data = try JSONEncoder().encode(game)
            let restored = try JSONDecoder().decode(GameState.self, from: data)
            XCTAssertEqual(restored, game)
            XCTAssertTrue(restored.isValid)
            XCTAssertEqual(restored.harvest, game.harvest)
        }
    }
    func testCorruptedSaveRejectsOverlappingPlacements() throws {
        var game = GameState(level: level(deck: [Plot(.tree,.sun),Plot(.tree,.water)]))
        _ = game.place(at: Position(0,0))
        _ = game.place(at: Position(1,0))
        let data = try JSONEncoder().encode(game)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String:Any])
        var placements = try XCTUnwrap(json["placements"] as? [[String:Any]])
        placements[1] = placements[0]
        json["placements"] = placements
        let corrupt = try JSONSerialization.data(withJSONObject: json)
        XCTAssertThrowsError(try JSONDecoder().decode(GameState.self, from: corrupt))
    }
    func testEveryHandcraftedLevelHasLegalGoldSolution() throws {
        XCTAssertEqual(LevelCatalog.campaign.count, 24)
        XCTAssertEqual(Set(LevelCatalog.campaign.map(\.id)).count, 24)
        XCTAssertEqual(Set(LevelCatalog.campaign.map(\.chapterIndex)), Set(0..<4))
        for level in LevelCatalog.campaign {
            XCTAssertTrue(level.isValid, level.id)
            XCTAssertEqual(level.solution.count, level.deck.count, level.id)
            var game = GameState(level: level)
            for placement in level.solution {
                XCTAssertEqual(game.place(at: placement.anchor, rotation: placement.rotation), .placed, level.id)
            }
            XCTAssertGreaterThanOrEqual(game.harvest.score, level.goldTarget, level.id)
            XCTAssertTrue(game.finish(), level.id)
            XCTAssertEqual(level.stars(for: game.harvest.score), 3, level.id)
        }
    }
    func testSeededRunsAreDeterministicAndHaveValidWitnesses() {
        for seed in UInt64(0)..<200 {
            let level = LevelCatalog.seeded(seed: seed)
            XCTAssertEqual(level, LevelCatalog.seeded(seed: seed))
            XCTAssertTrue(level.isValid)
            var game = GameState(level: level)
            for placement in level.solution { XCTAssertEqual(game.place(at: placement.anchor, rotation: placement.rotation), .placed, "seed \(seed)") }
            XCTAssertGreaterThanOrEqual(game.harvest.score, level.goldTarget, "seed \(seed)")
            XCTAssertTrue(game.finish())
        }
    }
    func testStarThresholdBoundaries() {
        let level = Level(id:"stars",title:"",chapterIndex:0,subtitle:"",size:5,fixedCells:[],deck:[Plot(.tree,.sun)],target:4,silverTarget:6,goldTarget:8,solution:[])
        XCTAssertEqual((0...9).map { level.stars(for:$0) }, [0,0,0,0,1,1,2,2,3,3])
    }

    func testHintsFollowLegalWitnessAndRequireRestartForDifferentPath() {
        let authored = LevelCatalog.campaign[3]
        var game = GameState(level: authored)
        for step in authored.solution {
            XCTAssertEqual(game.hint, .placement(step))
            XCTAssertEqual(game.place(at: step.anchor, rotation: step.rotation), .placed)
        }
        XCTAssertEqual(game.hint, .readyToHarvest)
        XCTAssertTrue(game.finish())
        XCTAssertEqual(game.hint, .unavailable)

        game = GameState(level: LevelCatalog.campaign[0])
        XCTAssertEqual(game.place(at: Position(0, 0)), .placed)
        let preserved = game
        XCTAssertEqual(game.hint, .restartRequired)
        XCTAssertEqual(game, preserved, "Requesting a hint must never reset the player's work.")
        game.reset()
        XCTAssertEqual(game.hint, .placement(game.level.solution[0]))
    }

    func testMalformedWitnessesNeverProduceUnsafeHints() {
        let base = LevelCatalog.campaign[1]
        let invalid: [[Placement]] = [
            [],
            [base.solution[0]],
            [base.solution[0], base.solution[0]],
            [Placement(Int.max, 0, .east), base.solution[1]],
            [Placement(Int.min, 0, .west), base.solution[1]],
            [Placement(4, 4, .east), base.solution[1]]
        ]
        for path in invalid {
            let damaged = Level(id: base.id, title: base.title, chapterIndex: base.chapterIndex,
                                subtitle: base.subtitle, size: base.size, fixedCells: base.fixedCells,
                                deck: base.deck, target: base.target, silverTarget: base.silverTarget,
                                goldTarget: base.goldTarget, solution: path)
            XCTAssertFalse(damaged.hasValidSolution)
            XCTAssertEqual(GameState(level: damaged).hint, .unavailable)
        }
        let fixture = level()
        XCTAssertTrue(fixture.isValid, "Rules-only fixtures may intentionally omit a guide.")
        XCTAssertFalse(fixture.hasValidSolution)
    }

    func testCampaignWitnessesFitConservativeSavedScoreBounds() {
        for level in LevelCatalog.campaign {
            XCTAssertTrue(level.hasValidSolution, level.id)
            var game = GameState(level: level)
            for step in level.solution { _ = game.place(at: step.anchor, rotation: step.rotation) }
            XCTAssertLessThanOrEqual(game.harvest.score, level.scoreUpperBound, level.id)
        }
    }
}
