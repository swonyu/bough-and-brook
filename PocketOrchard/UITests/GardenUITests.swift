import XCTest
import UIKit

final class GardenUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws { continueAfterFailure = false; app = XCUIApplication(); XCUIDevice.shared.orientation = .portrait }
    override func tearDownWithError() throws { XCUIDevice.shared.orientation = .portrait }

    private func launch(_ args: [String] = []) {
        app.launchArguments = ["-ui-testing"] + args
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
    }
    private func reveal(_ element: XCUIElement, up: Bool = true) {
        for _ in 0..<10 {
            if element.isHittable { return }
            let scroll = contentScroll
            guard scroll.exists else { return }
            if element.exists { if element.frame.midY < app.frame.midY { scroll.swipeDown() } else { scroll.swipeUp() } }
            else if up { scroll.swipeUp() } else { scroll.swipeDown() }
        }
    }
    private func tap(_ id: String) {
        let element = app.buttons[id]
        reveal(element)
        if !element.exists { XCTAssertTrue(element.waitForExistence(timeout: 3), "Missing \(id)") }
        XCTAssertTrue(element.isHittable, "Not hittable: \(id)")
        element.tap()
    }
    private func top() {
        let scroll = contentScroll
        guard scroll.exists else { return }
        for _ in 0..<8 {
            if app.staticTexts["level-title"].isHittable || app.staticTexts["home-title"].isHittable { return }
            scroll.swipeDown()
        }
    }
    private var contentScroll: XCUIElement {
        let garden = app.scrollViews["garden-scroll"]
        return garden.exists ? garden : app.scrollViews.firstMatch
    }
    private var scoreElement: XCUIElement { app.descendants(matching: .any)["score"] }
    private func setToggle(_ id: String, on: Bool) {
        let toggle = app.switches[id]
        reveal(toggle)
        XCTAssertTrue(toggle.waitForExistence(timeout: 3), "Missing toggle: \(id)")
        let expected = on ? "1" : "0"
        if (toggle.value as? String) != expected {
            // SwiftUI exposes the complete row as a switch. Its track is at the trailing edge.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 3), .completed, "Toggle did not change: \(id)")
        XCTAssertEqual(toggle.value as? String, expected)
    }
    private func rotate(to orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        let landscape = orientation == .landscapeLeft || orientation == .landscapeRight
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let frame = self.app.frame
            return landscape ? frame.width > frame.height : frame.height > frame.width
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 5), .completed, "Rotation did not settle")
        XCTAssertTrue(app.buttons["garden-home"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["garden-home"].isHittable)
    }
    private func boardLabels() -> [String] {
        (0..<25).map { app.buttons["cell-\($0 / 5)-\($0 % 5)"].label }
    }
    private func backgroundAndResume() {
        XCUIDevice.shared.press(.home)
        let backgrounded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [backgrounded], timeout: 5), .completed, "The app did not enter the background")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }
    private func enterSeed(_ value: String) {
        let field = app.textFields["seed"]
        reveal(field); field.tap()
        let old = (field.value as? String) ?? ""
        if !old.isEmpty && old != "Seed" { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count)) }
        if !value.isEmpty { field.typeText(value) }
        if app.buttons["seed-keyboard-done"].exists { app.buttons["seed-keyboard-done"].tap() }
    }
    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    func test01OnboardingAndPersistence() {
        launch()
        snapshot("01-onboarding")
        tap("begin")
        XCTAssertTrue(app.staticTexts["A Little Light"].exists)
        tap("hint"); tap("plant")
        XCTAssertTrue(app.buttons["harvest"].exists)
        tap("undo")
        XCTAssertFalse(app.buttons["harvest"].exists)
        tap("hint"); tap("plant")
        app.terminate()
        launch(["-keep-save"])
        tap("continue")
        XCTAssertTrue(app.buttons["harvest"].exists)
        top(); snapshot("02-resumed-orchard")
        tap("harvest")
        XCTAssertTrue(app.staticTexts["A lovely harvest."].exists)
        snapshot("03-harvest")
        tap("next-level")
        top(); tap("garden-home")
        top(); tap("settings")
        setToggle("sound-toggle", on: false)
        setToggle("haptic-toggle", on: false)
        setToggle("motion-toggle", on: true)
        snapshot("04-settings")
        app.buttons["Done"].tap()
        app.terminate()
        launch(["-keep-save"])
        tap("settings")
        XCTAssertEqual(app.switches["sound-toggle"].value as? String, "0")
        XCTAssertEqual(app.switches["haptic-toggle"].value as? String, "0")
        XCTAssertEqual(app.switches["motion-toggle"].value as? String, "1")
    }

    func test02CompleteCampaignWithHints() {
        launch(["-skip-onboarding"])
        tap("next-orchard")
        let counts = [1,2,1,3,2,3,1,2,3,3,4,4,1,2,2,3,3,4,5,5,6,6,6,6]
        for (index, count) in counts.enumerated() {
            for _ in 0..<count { tap("hint"); tap("plant") }
            if [0,5,11,17,23].contains(index) { top(); snapshot("campaign-\(index + 1)") }
            if index == 20 { top(); snapshot("store-01-orchard") }
            tap("harvest")
            XCTAssertTrue(app.staticTexts["A lovely harvest."].exists, "Level \(index + 1) did not finish")
            if index == 20 { snapshot("store-02-harvest") }
            if index < 23 { tap("next-level") }
        }
        snapshot("05-campaign-finished")
        top(); tap("garden-home")
        top(); snapshot("06-progress")
        XCTAssertTrue(app.staticTexts["24 / 24 harvested"].exists)
        snapshot("store-03-garden-path")
    }

    func test03SeedRetryAndInterruption() {
        launch(["-skip-onboarding"])
        tap("grow-seed")
        top(); XCTAssertTrue(app.staticTexts["Seed 1"].exists)
        tap("hint"); tap("plant")
        top(); tap("garden-home")
        tap("continue")
        tap("undo")
        tap("hint"); tap("plant")
        tap("retry")
        app.buttons["Start fresh"].tap()
        tap("hint"); tap("plant")
        let beforeBoard = boardLabels()
        let beforeScore = scoreElement.label
        let beforeRotation = app.staticTexts["rotation-label"].label
        backgroundAndResume()
        XCTAssertEqual(boardLabels(), beforeBoard, "Backgrounding changed the planting")
        XCTAssertEqual(scoreElement.label, beforeScore)
        XCTAssertEqual(app.staticTexts["rotation-label"].label, beforeRotation)
        app.terminate()
        launch(["-keep-save"])
        tap("continue")
        XCTAssertEqual(boardLabels(), beforeBoard, "Relaunch changed the seeded planting")
        XCTAssertEqual(scoreElement.label, beforeScore)
        XCTAssertEqual(app.staticTexts["rotation-label"].label, beforeRotation)
        top(); snapshot("07-seeded-resume")
        tap("field-notes")
        XCTAssertTrue(app.staticTexts["A happy tree needs two things."].exists)
        snapshot("08-field-notes")
    }

    func test04AccessibilityLayout() {
        launch(["-qa-level", "21", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        snapshot("09-accessibility-large-type")
        tap("hint"); tap("plant")
        rotate(to: .landscapeLeft)
        snapshot("10-landscape-large-type")
        tap("hint"); tap("plant")
        rotate(to: .portrait)
        top(); snapshot("11-accessibility-board")
    }

    func test05StoreScreenshots() {
        // Normal UI only. Campaign captures come from test02's real progression.
        launch()
        snapshot("store-04-welcome")
        tap("begin"); top(); tap("garden-home")
        tap("grow-seed")
        for _ in 0..<12 {
            if !app.buttons["plant"].exists { break }
            tap("hint"); tap("plant")
        }
        XCTAssertFalse(app.buttons["plant"].exists, "The bounded seeded planting should be complete")
        XCTAssertTrue(app.buttons["harvest"].exists)
        top(); snapshot("store-05-seeded-garden")
        tap("field-notes")
        snapshot("store-06-field-notes")
    }

    func test06CorruptedSaveRecoveryAndReset() {
        launch(["-qa-corrupt-save"])
        XCTAssertTrue(app.alerts["Save needs attention"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        XCUIDevice.shared.press(.home); app.terminate()
        launch(["-keep-save"])
        XCTAssertTrue(app.alerts["Save needs attention"].waitForExistence(timeout: 5))
        app.alerts.buttons["OK"].tap()
        tap("begin"); tap("hint"); tap("plant")
        top(); tap("garden-home"); top(); tap("settings")
        tap("reset-all")
        app.alerts.buttons["Reset all progress"].tap()
        XCTAssertTrue(app.buttons["begin"].waitForExistence(timeout: 5))
    }
    func test07SeedValidationAndReplacementCancellation() {
        launch(["-skip-onboarding"])
        for invalid in ["", "18446744073709551616"] {
            enterSeed(invalid); tap("grow-seed")
            XCTAssertTrue(app.staticTexts["seed-error"].exists)
            XCTAssertFalse(app.buttons["plant"].exists, "Invalid seed started a garden")
        }
        enterSeed("0"); tap("grow-seed")
        XCTAssertTrue(app.staticTexts["Seed 0"].exists)
        tap("hint"); tap("plant")
        let planted = boardLabels()
        top(); tap("garden-home")
        enterSeed("18446744073709551615"); tap("grow-seed")
        XCTAssertTrue(app.buttons["Keep my current orchard"].waitForExistence(timeout: 3))
        app.buttons["Keep my current orchard"].tap()
        top(); tap("continue")
        XCTAssertEqual(boardLabels(), planted)
        top(); tap("garden-home")
        enterSeed("18446744073709551615"); tap("grow-seed")
        app.buttons["Start new orchard"].tap()
        XCTAssertTrue(app.staticTexts["Seed 18446744073709551615"].exists)
        tap("hint"); tap("plant")
        XCTAssertTrue(app.buttons["undo"].isEnabled)
        snapshot("12-extreme-seed")
    }

    func test08DivergentHintAndTreeInspection() {
        launch(["-qa-level", "1"])
        tap("cell-0-0"); tap("plant")
        let divergent = boardLabels()
        tap("hint")
        XCTAssertTrue(app.buttons["Keep my path"].waitForExistence(timeout: 3))
        app.buttons["Keep my path"].tap()
        XCTAssertEqual(boardLabels(), divergent)
        tap("hint"); app.buttons["Restart with a hint"].tap(); tap("plant")
        XCTAssertTrue(app.buttons["harvest"].exists)
        tap("cell-2-3")
        XCTAssertTrue(app.staticTexts["tree-inspection"].exists)
        let explanation = app.staticTexts["tree-inspection"].label.lowercased()
        XCTAssertTrue(explanation.contains("sun"))
        XCTAssertTrue(explanation.contains("water"))
        XCTAssertEqual(scoreElement.label, "Harvest 2 of 2 fruit")
        snapshot("13-tree-inspection")
        tap("close-tree-inspection")
        XCTAssertFalse(app.staticTexts["tree-inspection"].exists)
        XCTAssertEqual(app.staticTexts["garden-message"].label, "Your orchard is ready to harvest.")
        XCTAssertTrue(app.staticTexts["garden-message"].isHittable)
    }

    func test09SettingsPersistWithoutDismissingSheet() {
        launch(["-skip-onboarding"])
        tap("settings")
        XCTAssertEqual(app.switches["sound-toggle"].value as? String, "1")
        XCTAssertEqual(app.switches["haptic-toggle"].value as? String, "1")
        XCTAssertEqual(app.switches["motion-toggle"].value as? String, "0")
        setToggle("sound-toggle", on: false)
        setToggle("haptic-toggle", on: false)
        setToggle("motion-toggle", on: true)
        app.terminate()
        launch(["-keep-save", "-skip-onboarding"])
        tap("settings")
        XCTAssertEqual(app.switches["sound-toggle"].value as? String, "0")
        XCTAssertEqual(app.switches["haptic-toggle"].value as? String, "0")
        XCTAssertEqual(app.switches["motion-toggle"].value as? String, "1")
    }

    func test10AccessibilityAudit() throws {
        launch(["-qa-level", "21"])
        top()
        snapshot("14-accessibility-audit")
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "Accessibility hierarchy before audit"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        let previousContinuation = continueAfterFailure
        continueAfterFailure = true
        defer { continueAfterFailure = previousContinuation }
        var issueNumber = 0
        try app.performAccessibilityAudit(for: .all) { issue in
            issueNumber += 1
            var details = "Audit type: \(issue.auditType.rawValue)\nSummary: \(issue.compactDescription)\nDetails: \(issue.detailedDescription)"
            if let element = issue.element {
                do {
                    let snapshot = try element.snapshot()
                    details += "\nIdentifier: \(snapshot.identifier)\nLabel: \(snapshot.label)\nValue: \(String(describing: snapshot.value))\nElement type: \(snapshot.elementType.rawValue)\nFrame: \(snapshot.frame)\nEnabled: \(snapshot.isEnabled)\nSnapshot: \(snapshot.dictionaryRepresentation)"
                } catch { details += "\nElement snapshot failed: \(error)" }
            } else { details += "\nThe audit supplied no associated element." }
            let attachment = XCTAttachment(string: details)
            attachment.name = "Accessibility issue \(issueNumber)"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            return false
        }
    }

    private func usableFrame(_ frame: CGRect) -> Bool {
        !frame.isNull && !frame.isInfinite && frame.width > 0 && frame.height > 0
            && [frame.minX, frame.minY, frame.maxX, frame.maxY].allSatisfy { $0.isFinite }
    }
    private func frame(_ frame: CGRect, fitsIn viewport: CGRect) -> Bool {
        usableFrame(frame) && usableFrame(viewport) && viewport.insetBy(dx: -1, dy: -1).contains(frame)
    }
    private func assertPortraitPlantingLayout(file: StaticString = #filePath, line: UInt = #line) {
        let dock = app.otherElements["planting-dock"]
        let viewport = app.scrollViews["garden-scroll"].frame.intersection(app.frame)
        XCTAssertTrue(usableFrame(viewport), "Missing visible garden viewport", file: file, line: line)
        XCTAssertTrue(frame(dock.frame, fitsIn: app.frame), "The complete dock must fit on screen", file: file, line: line)
        for index in 0..<25 {
            let cell = app.buttons["cell-\(index / 5)-\(index % 5)"]
            let bounds = cell.frame
            XCTAssertTrue(cell.isHittable, "Cell \(index) must be reachable without scrolling", file: file, line: line)
            XCTAssertGreaterThanOrEqual(bounds.width, 44, file: file, line: line)
            XCTAssertGreaterThanOrEqual(bounds.height, 44, file: file, line: line)
            XCTAssertTrue(frame(bounds, fitsIn: viewport), "Cell \(index) is clipped by the scroll viewport: \(bounds) in \(viewport)", file: file, line: line)
            XCTAssertFalse(bounds.intersects(dock.frame), "The dock overlaps cell \(index)", file: file, line: line)
        }
        let feedback = app.staticTexts["garden-message"]
        XCTAssertEqual(app.staticTexts.matching(identifier: "garden-message").count, 1, file: file, line: line)
        XCTAssertFalse(feedback.label.isEmpty, file: file, line: line)
        XCTAssertTrue(feedback.isHittable, "Feedback must be visible without a reveal swipe", file: file, line: line)
        XCTAssertTrue(frame(feedback.frame, fitsIn: dock.frame.intersection(app.frame)), "Feedback is clipped outside the dock", file: file, line: line)
        XCTAssertLessThanOrEqual(feedback.frame.maxY, app.staticTexts["rotation-label"].frame.minY + 1, "Feedback overlaps the plot description", file: file, line: line)
    }

    func test11LayoutEvidence() {
        launch(["-qa-level", "21"])
        XCTAssertTrue(app.staticTexts["Orchard in Full"].exists)
        let dock = app.otherElements["planting-dock"]
        XCTAssertEqual(app.otherElements.matching(identifier: "planting-dock").count, 1)
        for id in ["rotate", "plant", "undo", "hint", "retry"] {
            XCTAssertEqual(app.buttons.matching(identifier: id).count, 1, "Control must have one identity: \(id)")
            XCTAssertGreaterThanOrEqual(app.buttons[id].frame.height, 44, "Small control: \(id)")
        }
        assertPortraitPlantingLayout()
        snapshot("layout-01-portrait")
        // Deliberately use direct taps. A reveal helper must not repair a clipped layout.
        app.buttons["cell-4-4"].tap()
        XCTAssertEqual(app.staticTexts["garden-message"].label, "Both halves need to fit inside the orchard.")
        XCTAssertFalse(app.buttons["plant"].isEnabled)
        assertPortraitPlantingLayout()
        snapshot("layout-01b-invalid-preview")
        XCTAssertTrue(app.buttons["hint"].isHittable)
        app.buttons["hint"].tap()
        let boardSettled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let viewport = self.app.scrollViews["garden-scroll"].frame.intersection(self.app.frame)
            return (0..<25).allSatisfy { index in
                self.frame(self.app.buttons["cell-\(index / 5)-\(index % 5)"].frame, fitsIn: viewport)
            }
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [boardSettled], timeout: 5), .completed, "Hint did not leave the complete board visible")
        XCTAssertTrue(app.staticTexts["garden-message"].label.hasPrefix("Try row 4, column 3, facing down."))
        XCTAssertTrue(app.buttons["plant"].isEnabled)
        assertPortraitPlantingLayout()
        snapshot("layout-01c-hint-preview")
        rotate(to: .landscapeLeft)
        for index in 0..<25 {
            let cell = app.buttons["cell-\(index / 5)-\(index % 5)"]
            XCTAssertTrue(cell.isHittable)
            XCTAssertGreaterThanOrEqual(cell.frame.width, 44)
            XCTAssertGreaterThanOrEqual(cell.frame.height, 44)
            XCTAssertTrue(frame(cell.frame, fitsIn: app.frame))
            XCTAssertFalse(cell.frame.intersects(dock.frame), "Landscape dock overlaps the board")
        }
        snapshot("layout-02-landscape")
        // The landscape feedback belongs to the right-hand scroller, not the fixed dock.
        let feedback = app.staticTexts["garden-message"]
        for _ in 0..<3 {
            if frame(feedback.frame, fitsIn: contentScroll.frame.intersection(app.frame)) { break }
            contentScroll.swipeUp()
        }
        XCTAssertTrue(frame(feedback.frame, fitsIn: contentScroll.frame.intersection(app.frame)), "Landscape feedback must be fully reachable")
        snapshot("layout-02b-landscape-feedback")
        rotate(to: .portrait)
    }


    private func openRewardPreview() {
        top(); tap("garden-home"); top(); tap("settings"); tap("rewarded-preview")
        XCTAssertTrue(app.staticTexts["rewarded-mock-notice"].waitForExistence(timeout: 3))
    }
    private func closeRewardPreviewToGarden() {
        tap("rewarded-close")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 3))
        app.buttons["Done"].tap()
        top(); tap("continue")
    }

    func test12MockRewardCancellationAndCosmetic() {
        launch(["-qa-level", "1", "-mock-rewarded-preview"])
        let originalBoard = boardLabels()
        let originalScore = scoreElement.label
        openRewardPreview()
        XCTAssertFalse(app.buttons["rewarded-request"].isEnabled, "Fresh launch must not trust cached permission")
        tap("rewarded-allow")
        tap("rewarded-request")
        XCTAssertTrue(app.buttons["rewarded-finish"].waitForExistence(timeout: 3))
        tap("rewarded-cancel")
        XCTAssertFalse(app.staticTexts["rewarded-earned"].exists)
        tap("rewarded-request"); tap("rewarded-finish")
        XCTAssertTrue(app.staticTexts["rewarded-earned"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["rewarded-request"].isEnabled, "The cosmetic cannot be stacked")
        snapshot("qa-local-reward-earned")
        closeRewardPreviewToGarden()
        XCTAssertEqual(boardLabels(), originalBoard, "A cosmetic must not change the planting")
        XCTAssertEqual(scoreElement.label, originalScore)
        top(); snapshot("qa-local-blossom-frame")
        tap("hint"); tap("plant")
        XCTAssertTrue(app.buttons["harvest"].exists, "Core hints and planting remain free")
        tap("undo")
        XCTAssertFalse(app.buttons["harvest"].exists)
    }

    func test13MockOfflineBackgroundAndWithdrawalKeepPlayAvailable() {
        launch(["-qa-level", "1", "-mock-rewarded-preview"])
        let originalBoard = boardLabels()
        openRewardPreview()
        tap("rewarded-allow")
        tap("rewarded-availability")
        XCTAssertTrue(app.buttons["Offline"].waitForExistence(timeout: 3))
        app.buttons["Offline"].tap()
        tap("rewarded-request")
        XCTAssertTrue(app.staticTexts["rewarded-status"].label.contains("Offline simulation"))
        XCTAssertFalse(app.staticTexts["rewarded-earned"].exists)
        tap("rewarded-availability")
        app.buttons["Available"].tap()
        tap("rewarded-request")
        XCTAssertTrue(app.buttons["rewarded-finish"].waitForExistence(timeout: 3))
        backgroundAndResume()
        XCTAssertFalse(app.buttons["rewarded-finish"].exists, "Backgrounding must invalidate the pending presentation")
        XCTAssertFalse(app.staticTexts["rewarded-earned"].exists)
        tap("rewarded-request")
        tap("rewarded-withdraw")
        XCTAssertFalse(app.buttons["rewarded-finish"].exists)
        XCTAssertFalse(app.buttons["rewarded-request"].isEnabled)
        XCTAssertFalse(app.staticTexts["rewarded-earned"].exists)
        closeRewardPreviewToGarden()
        XCTAssertEqual(boardLabels(), originalBoard)
        tap("hint"); tap("plant")
        XCTAssertTrue(app.buttons["harvest"].exists)
        let plantedBoard = boardLabels()
        let plantedScore = scoreElement.label
        app.terminate()
        launch(["-keep-save", "-mock-rewarded-preview"])
        tap("continue")
        XCTAssertEqual(boardLabels(), plantedBoard, "Declining the optional reward must not prevent garden restoration")
        XCTAssertEqual(scoreElement.label, plantedScore)
        XCTAssertTrue(app.buttons["harvest"].exists)
        openRewardPreview()
        XCTAssertEqual(app.staticTexts["rewarded-status"].label, "Mock privacy status has not been refreshed.")
        XCTAssertFalse(app.buttons["rewarded-request"].isEnabled, "Each launch needs a fresh readiness result")
        XCTAssertFalse(app.staticTexts["rewarded-earned"].exists)
    }

    func test14LargestStandardHomeAccessibility() throws {
        launch(["-skip-onboarding", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        snapshot("quality-01-home-largest-standard-type")
        try app.performAccessibilityAudit(for: .all)
        reveal(app.buttons["level-1"])
        XCTAssertTrue(app.buttons["level-1"].isHittable)
        snapshot("quality-02-campaign-largest-standard-type")
        try app.performAccessibilityAudit(for: .all)
    }

    func test15ReducedMotionAndBothLandscapeDirections() {
        launch(["-qa-level", "1"])
        top(); tap("garden-home"); top(); tap("settings")
        setToggle("motion-toggle", on: true)
        app.buttons["Done"].tap()
        tap("continue"); tap("hint")
        let previewValues = (0..<25).map { app.buttons["cell-\($0 / 5)-\($0 % 5)"].value as? String }
        XCTAssertEqual(previewValues.compactMap { $0 }.filter { $0.hasPrefix("Preview:") }.count, 2, "The rotation check must begin with an actual two-square preview")
        XCTAssertTrue(app.buttons["plant"].isEnabled)
        let previewRotation = app.staticTexts["rotation-label"].label
        rotate(to: .landscapeRight)
        XCTAssertEqual((0..<25).map { app.buttons["cell-\($0 / 5)-\($0 % 5)"].value as? String }, previewValues)
        XCTAssertEqual(app.staticTexts["rotation-label"].label, previewRotation)
        snapshot("quality-03-landscape-right-reduced-motion-preview")
        tap("plant"); tap("cell-2-3")
        XCTAssertTrue(app.staticTexts["tree-inspection"].exists)
        let explanation = app.staticTexts["tree-inspection"].label
        rotate(to: .landscapeLeft)
        reveal(app.staticTexts["tree-inspection"])
        XCTAssertEqual(app.staticTexts["tree-inspection"].label, explanation)
        snapshot("quality-04-landscape-left-tree-details")
        tap("close-tree-inspection")
        rotate(to: .portrait)
        XCTAssertEqual(app.staticTexts["garden-message"].label, "Your orchard is ready to harvest.")
        tap("undo")
        XCTAssertFalse(app.buttons["harvest"].exists)
        top(); tap("garden-home"); top(); tap("settings")
        XCTAssertEqual(app.switches["motion-toggle"].value as? String, "1")
        // Captures and state assertions do not establish the absence of animation.
        // Inspect the native recording and physical device behavior separately.
    }

    func test16LargestAccessibilityTypeOutsideGameplay() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        snapshot("quality-05-welcome-accessibility-type")
        tap("begin"); top(); tap("field-notes")
        XCTAssertTrue(app.staticTexts["A happy tree needs two things."].exists)
        snapshot("quality-06-field-notes-accessibility-type")
        app.buttons["Done"].tap()
        top(); tap("garden-home")
        snapshot("quality-07-home-accessibility-type")
        enterSeed("42"); tap("grow-seed")
        XCTAssertTrue(app.staticTexts["Seed 42"].exists)
        tap("hint"); tap("plant")
        top(); snapshot("quality-08-seeded-accessibility-type")
    }
}

// Explicitly selected on an owned QA simulator/device; never part of ordinary functional checks.
// The runner injects TEST_RUNNER_ORCHARD_OWNED_QA_SURVEY=1. No debug fixtures are used,
// so the same workloads can exercise a Release build through ordinary game controls.
final class GardenPerformanceTests: XCTestCase {
    private var app: XCUIApplication!
    private var recordedPreferences: String?

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["ORCHARD_OWNED_QA_SURVEY"] == "1" else {
            throw XCTSkip("Select the bounded performance survey on an owned QA surface.")
        }
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        guard app != nil else { return }
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    private var scroll: XCUIElement {
        let garden = app.scrollViews["garden-scroll"]
        return garden.exists ? garden : app.scrollViews.firstMatch
    }

    private func tap(_ id: String) {
        let element = app.buttons[id]
        for _ in 0..<10 {
            if element.isHittable { break }
            guard scroll.exists else { break }
            if element.exists && element.frame.midY < app.frame.midY { scroll.swipeDown() }
            else { scroll.swipeUp() }
        }
        XCTAssertTrue(element.isHittable, "Survey setup cannot reach \(id)")
        element.tap()
    }

    private func prepareHome() {
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        if app.buttons["begin"].exists {
            tap("begin")
            tap("garden-home")
        }
        XCTAssertTrue(app.staticTexts["home-title"].exists)
        XCTAssertTrue(app.staticTexts["home-title"].isHittable, "Each sample must start at the same home position")
        if recordedPreferences == nil {
            tap("settings")
            let motion = app.switches["motion-toggle"]
            if (motion.value as? String) != "0" {
                motion.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
                let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: motion)
                XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 3), .completed)
            }
            recordedPreferences = "In-app Reduce Motion: \(motion.value ?? "unavailable"); sound: \(app.switches["sound-toggle"].value ?? "unavailable"); haptics: \(app.switches["haptic-toggle"].value ?? "unavailable")"
            app.buttons["Done"].tap()
        }
    }

    private func prepareDenseSeededGarden() {
        prepareHome()
        tap("grow-seed") // The ordinary home starts with the deterministic seed 1.
        let decision = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.staticTexts["Seed 1"].exists || self.app.alerts["Plant a different orchard?"].exists
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [decision], timeout: 5), .completed)
        if app.alerts["Plant a different orchard?"].exists { app.alerts.buttons["Start new orchard"].tap() }
        XCTAssertTrue(app.staticTexts["Seed 1"].waitForExistence(timeout: 5))
        for _ in 0..<12 {
            if !app.buttons["plant"].exists { break }
            tap("hint"); tap("plant")
        }
        XCTAssertFalse(app.buttons["plant"].exists, "Seed 1 did not finish its bounded known path")
        XCTAssertTrue(app.buttons["harvest"].exists)
        tap("undo")
        XCTAssertTrue(app.buttons["plant"].exists)
        XCTAssertTrue(app.buttons["hint"].isHittable)
        XCTAssertTrue(app.buttons["undo"].isHittable)
    }

    private func boardLabels() -> [String] {
        (0..<25).map { app.buttons["cell-\($0 / 5)-\($0 % 5)"].label }
    }

    private var score: String { app.descendants(matching: .any)["score"].label }

    private func repeatLastPlot() {
        // Direct actions: UI automation and its waits remain part of the clock result.
        app.buttons["hint"].tap()
        app.buttons["plant"].tap()
        app.buttons["undo"].tap()
    }

    @MainActor private func attachContext(_ workload: String) {
        #if DEBUG
        let configuration = "Debug test bundle"
        #else
        let configuration = "Release test bundle"
        #endif
        #if targetEnvironment(simulator)
        let surface = "Simulator: host-dependent results, not physical iPhone evidence"
        #else
        let surface = "Physical device: identify model and OS in the run manifest"
        #endif
        let text = """
        Workload: \(workload)
        Build: \(configuration); verify app binary configuration in the run manifest
        Surface: \(surface)
        OS: \(UIDevice.current.systemVersion)
        App frame in points: \(app.frame)
        System Reduce Motion: \(UIAccessibility.isReduceMotionEnabled)
        \(recordedPreferences ?? "In-app preferences unavailable")
        Clock includes automation and waits. Keep native memory metric names/units; growth and peak are not interchangeable.
        App CPU, memory and hitch metrics target XCUIApplication, not the test runner.
        Keep every metric name, unit and sample. Missing animation samples are unavailable.
        """
        let attachment = XCTAttachment(string: text)
        attachment.name = "Performance workload context"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var surveyOptions: XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = 3 // XCTest also executes one discarded warm-up iteration.
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        return options
    }

    @MainActor func test01CampaignScrollingMetrics() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("App-targeted hitch metrics require iOS 26 or later.") }
        prepareHome()
        attachContext("Two slow upward campaign swipes; 3 recorded samples plus warm-up")
        let metrics: [any XCTMetric] = [
            XCTOSSignpostMetric.scrollingAndDecelerationMetric,
            XCTHitchMetric(application: app), XCTCPUMetric(application: app),
            XCTMemoryMetric(application: app), XCTClockMetric()
        ]
        measure(metrics: metrics, options: surveyOptions) {
            self.prepareHome()
            let campaign = self.app.scrollViews.firstMatch
            XCTAssertTrue(campaign.isHittable)
            let titleStartY = self.app.staticTexts["home-title"].frame.minY
            self.startMeasuring()
            campaign.swipeUp(velocity: .slow)
            campaign.swipeUp(velocity: .slow)
            self.stopMeasuring()
            XCTAssertLessThan(self.app.staticTexts["home-title"].frame.minY, titleStartY - 1, "The measured actions did not scroll the campaign")
        }
    }

    @MainActor func test02DenseGardenInteractionMetrics() throws {
        guard #available(iOS 26.0, *) else { throw XCTSkip("App-targeted hitch metrics require iOS 26 or later.") }
        prepareDenseSeededGarden()
        attachContext("Seed 1 with all but its final plot planted; 3 Hint/Plant/Undo cycles per sample; 3 recorded samples plus warm-up")
        let metrics: [any XCTMetric] = [
            XCTHitchMetric(application: app), XCTCPUMetric(application: app),
            XCTMemoryMetric(application: app), XCTClockMetric()
        ]
        measure(metrics: metrics, options: surveyOptions) {
            self.prepareDenseSeededGarden()
            let beforeBoard = self.boardLabels()
            let beforeScore = self.score
            self.startMeasuring()
            for _ in 0..<3 { self.repeatLastPlot() }
            self.stopMeasuring()
            XCTAssertEqual(self.boardLabels(), beforeBoard)
            XCTAssertEqual(self.score, beforeScore)
        }
    }

    @MainActor func test03SustainedSeededPlay() {
        prepareDenseSeededGarden()
        let beforeBoard = boardLabels()
        let beforeScore = score
        attachContext("60 final-plot Hint/Plant/Undo cycles; background/resume every 10 cycles; 600-second work deadline; external target-process memory samples required")
        let started = ProcessInfo.processInfo.systemUptime
        let formatter = ISO8601DateFormatter()
        var checkpoints: [String] = ["Started UTC: \(formatter.string(from: Date()))"]
        defer {
            checkpoints.append("Finished UTC: \(formatter.string(from: Date()))")
            checkpoints.append("Elapsed automated workload seconds: \(ProcessInfo.processInfo.systemUptime - started)")
            let attachment = XCTAttachment(string: checkpoints.joined(separator: "\n"))
            attachment.name = "Sustained play checkpoints"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        for cycle in 1...60 {
            guard ProcessInfo.processInfo.systemUptime - started < 600 else {
                XCTFail("The bounded sustained workload exceeded 600 seconds before cycle \(cycle)")
                return
            }
            repeatLastPlot()
            if cycle.isMultiple(of: 10) {
                XCTAssertEqual(boardLabels(), beforeBoard, "Planting changed after cycle \(cycle)")
                XCTAssertEqual(score, beforeScore)
                XCUIDevice.shared.press(.home)
                let backgrounded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
                }, object: app)
                XCTAssertEqual(XCTWaiter.wait(for: [backgrounded], timeout: 5), .completed, "The sustained checkpoint did not observe the app in the background")
                app.activate()
                XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
                XCTAssertEqual(boardLabels(), beforeBoard, "Background/resume changed the garden")
                XCTAssertEqual(score, beforeScore)
                checkpoints.append("Cycle \(cycle), UTC \(formatter.string(from: Date())), elapsed seconds \(ProcessInfo.processInfo.systemUptime - started)")
            }
        }
        XCTAssertLessThanOrEqual(ProcessInfo.processInfo.systemUptime - started, 600)
        XCTAssertEqual(boardLabels(), beforeBoard)
        XCTAssertEqual(score, beforeScore)
    }
}
