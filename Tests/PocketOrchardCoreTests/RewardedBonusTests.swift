import Foundation
import XCTest
@testable import PocketOrchardCore

final class RewardedBonusTests: XCTestCase {
    func testDefaultAndExplicitDisabledConfigurationsFailClosed() {
        for configuration in [RewardedBonusConfiguration.disabled] {
            var bonus = RewardedBonusCoordinator(configuration: configuration, gardenID: "orchard-1")
            XCTAssertEqual(bonus.updateReadiness(consent: .allowed, audience: .eligible,
                                                for: bonus.consentRequest), [])
            XCTAssertEqual(bonus.state, .unavailable(.disabled))
            XCTAssertFalse(bonus.canRequestBonus)
            XCTAssertEqual(bonus.requestBonus(), [])
            XCTAssertFalse(bonus.hasBlossomFrame)
            XCTAssertNil(bonus.earnedToken)
        }
        XCTAssertEqual(RewardedBonusCoordinator(gardenID: "orchard-1").state,
                       .unavailable(.disabled))
    }

    #if DEBUG
    private func ready(gardenID: String = "orchard-1") -> RewardedBonusCoordinator {
        var bonus = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: gardenID)
        XCTAssertEqual(bonus.updateReadiness(consent: .allowed, audience: .eligible,
                                            for: bonus.consentRequest), [])
        XCTAssertEqual(bonus.state, .idle)
        return bonus
    }

    private func token(in commands: [RewardedBonusCommand]) throws -> RewardedBonusToken {
        XCTAssertEqual(commands.count, 1)
        let command = try XCTUnwrap(commands.first)
        guard case .load(let token) = command else {
            XCTFail("An opt-in must begin with a load command")
            throw NSError(domain: "RewardedBonusTests", code: 1)
        }
        return token
    }

    /// This is the same boundary required of an app adapter: reject invalidated
    /// queued work before handing it to a provider, and route all callbacks back.
    private func drive(_ commands: [RewardedBonusCommand],
                       bonus: inout RewardedBonusCoordinator,
                       provider: inout MockRewardedBonusProvider) {
        var pending = commands
        var executed = 0
        while !pending.isEmpty {
            let command = pending.removeFirst()
            guard bonus.canExecute(command) else { continue }
            for event in provider.handle(command) {
                pending.append(contentsOf: bonus.receive(event))
            }
            executed += 1
            if executed > 10 {
                XCTFail("Unexpected automatic request/retry loop")
                return
            }
        }
    }

    private func present(_ bonus: inout RewardedBonusCoordinator,
                         provider: inout MockRewardedBonusProvider) throws -> RewardedBonusToken {
        let commands = bonus.requestBonus()
        let token = try self.token(in: commands)
        drive(commands, bonus: &bonus, provider: &provider)
        XCTAssertEqual(bonus.state, .presenting(token))
        XCTAssertEqual(provider.presentedToken, token)
        XCTAssertFalse(bonus.hasBlossomFrame)
        return token
    }

    func testFreshReadinessAndExplicitOptInAreBothRequired() {
        var bonus = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: "orchard-1")
        let provider = MockRewardedBonusProvider()
        XCTAssertEqual(bonus.state, .unavailable(.consentRequired))
        XCTAssertEqual(bonus.requestBonus(), [])
        XCTAssertEqual(bonus.updateReadiness(consent: .notRequired, audience: .eligible,
                                            for: bonus.consentRequest), [])
        XCTAssertTrue(bonus.canRequestBonus)
        XCTAssertEqual(bonus.state, .idle)
        XCTAssertNil(provider.loadedToken)
        XCTAssertNil(provider.presentedToken)
        XCTAssertFalse(bonus.hasBlossomFrame)
        XCTAssertEqual(bonus.requestBonus().count, 1)
        XCTAssertEqual(bonus.requestBonus(), [], "Repeated taps cannot start overlapping requests")
    }

    func testEveryConsentAndAudienceGateCombination() {
        for consent in [RewardedBonusConsent.unknown, .denied, .allowed, .notRequired] {
            for audience in [RewardedBonusAudience.unknown, .restricted, .eligible] {
                var bonus = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: "orchard-1")
                bonus.updateReadiness(consent: consent, audience: audience, for: bonus.consentRequest)
                let allowed = (consent == .allowed || consent == .notRequired) && audience == .eligible
                XCTAssertEqual(bonus.canRequestBonus, allowed, "\(consent), \(audience)")
                XCTAssertEqual(bonus.requestBonus().isEmpty, !allowed)
                XCTAssertFalse(bonus.hasBlossomFrame)
            }
        }
    }

    func testMissingOrBlankGardenCannotRequestCosmetic() {
        let gardens: [String?] = [nil, "", " \n "]
        for gardenID in gardens {
            var bonus = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: gardenID)
            bonus.updateReadiness(consent: .allowed, audience: .eligible, for: bonus.consentRequest)
            XCTAssertEqual(bonus.state, .unavailable(.noGarden))
            XCTAssertEqual(bonus.requestBonus(), [])
            XCTAssertEqual(bonus.beginGarden("orchard-1"), [])
            XCTAssertEqual(bonus.state, .idle)
        }
    }

    func testManualCompletionGrantsOneNonstackableCurrentGardenEntitlement() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let token = try present(&bonus, provider: &provider)
        for event in provider.clickPresentation(token) { bonus.receive(event) }
        XCTAssertNil(bonus.earnedToken)
        let completion = provider.completePresentation(token)
        XCTAssertEqual(completion, [.earned(token), .dismissed(token)])
        for event in completion { XCTAssertEqual(bonus.receive(event), []) }
        XCTAssertTrue(bonus.hasBlossomFrame)
        XCTAssertEqual(bonus.earnedToken, token)
        XCTAssertEqual(bonus.state, .rewarded)
        XCTAssertFalse(bonus.canRequestBonus)
        XCTAssertEqual(bonus.requestBonus(), [])
        for event in completion + [.earned(token), .clicked(token), .presented(token)] {
            XCTAssertEqual(bonus.receive(event), [])
            XCTAssertEqual(bonus.earnedToken, token)
            XCTAssertEqual(bonus.state, .rewarded)
        }
        XCTAssertEqual(provider.completePresentation(token), [])
    }

    func testEarnedBeforePresentationAndUnrelatedTokensAreRejected() throws {
        var bonus = ready()
        let token = try self.token(in: bonus.requestBonus())
        for event in [RewardedBonusProviderEvent.earned(token), .clicked(token), .dismissed(token)] {
            bonus.receive(event)
            XCTAssertFalse(bonus.hasBlossomFrame)
        }
        XCTAssertEqual(bonus.state, .loading(token))
        XCTAssertEqual(bonus.receive(.loaded(token)), [.present(token)])
        bonus.receive(.earned(token))
        XCTAssertFalse(bonus.hasBlossomFrame, "Loaded is not the same as actually presented")
        bonus.receive(.presented(token))
        var unrelated = ready()
        let otherToken = try self.token(in: unrelated.requestBonus())
        bonus.receive(.earned(otherToken))
        XCTAssertFalse(bonus.hasBlossomFrame)
        bonus.receive(.earned(token))
        XCTAssertEqual(bonus.earnedToken, token)
        XCTAssertEqual(bonus.state, .presenting(token), "Earned does not pretend the presentation closed")
        bonus.receive(.earned(otherToken))
        bonus.receive(.earned(token))
        bonus.receive(.loaded(token))
        XCTAssertEqual(bonus.earnedToken, token)
        bonus.receive(.dismissed(token))
        XCTAssertEqual(bonus.state, .rewarded)
    }

    func testClickDismissAndLateEarnedCannotGrant() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let old = try present(&bonus, provider: &provider)
        for event in provider.clickPresentation(old) + provider.dismissPresentation(old) {
            bonus.receive(event)
        }
        XCTAssertEqual(bonus.state, .unavailable(.dismissed))
        XCTAssertFalse(bonus.hasBlossomFrame)
        bonus.receive(.earned(old))
        XCTAssertFalse(bonus.hasBlossomFrame)
        let retry = try token(in: bonus.requestBonus())
        XCTAssertNotEqual(retry, old)
        for event in [RewardedBonusProviderEvent.loaded(old), .presented(old), .earned(old)] {
            bonus.receive(event)
        }
        XCTAssertEqual(bonus.state, .loading(retry))
        XCTAssertNil(bonus.earnedToken)
    }

    func testOfflineNoFillAndLoadFailureNeedFreshOptInForRetry() throws {
        let cases: [(MockRewardedBonusProvider.Availability, RewardedBonusUnavailableReason)] = [
            (.offline, .offline), (.noFill, .noFill), (.loadFailure, .loadFailure)
        ]
        for (availability, reason) in cases {
            var bonus = ready()
            var provider = MockRewardedBonusProvider(availability: availability)
            let commands = bonus.requestBonus()
            let old = try token(in: commands)
            drive(commands, bonus: &bonus, provider: &provider)
            XCTAssertEqual(bonus.state, .unavailable(reason))
            XCTAssertNil(provider.loadedToken)
            XCTAssertNil(provider.presentedToken)
            XCTAssertFalse(bonus.hasBlossomFrame)
            XCTAssertTrue(bonus.canRequestBonus)
            bonus.receive(.earned(old))
            XCTAssertFalse(bonus.hasBlossomFrame)
            provider.availability = .available
            XCTAssertNil(provider.presentedToken, "Availability alone must not auto-retry")
            let retry = try present(&bonus, provider: &provider)
            XCTAssertNotEqual(retry, old)
            for event in provider.completePresentation(retry) { bonus.receive(event) }
            XCTAssertEqual(bonus.earnedToken, retry)
        }
    }

    func testPresentationFailureDoesNotEarnAndCanBeRetriedExplicitly() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider(availability: .presentationFailure)
        let commands = bonus.requestBonus()
        let old = try token(in: commands)
        drive(commands, bonus: &bonus, provider: &provider)
        XCTAssertEqual(bonus.state, .unavailable(.presentationFailure))
        XCTAssertNil(provider.presentedToken)
        bonus.receive(.presented(old))
        bonus.receive(.earned(old))
        XCTAssertNil(bonus.earnedToken)
        provider.availability = .available
        let retry = try present(&bonus, provider: &provider)
        XCTAssertNotEqual(retry, old)
        for event in provider.completePresentation(retry) { bonus.receive(event) }
        XCTAssertEqual(bonus.earnedToken, retry)
    }

    func testCancellationInvalidatesLoadingQueuedPresentationAndActivePresentation() throws {
        for phase in 0...2 {
            var bonus = ready()
            let load = bonus.requestBonus()
            let old = try token(in: load)
            var pending = load
            if phase >= 1 { pending = bonus.receive(.loaded(old)) }
            if phase == 2 { bonus.receive(.presented(old)) }
            XCTAssertEqual(bonus.cancel(), [.cancel(old)])
            XCTAssertEqual(bonus.cancel(), [])
            for command in pending { XCTAssertFalse(bonus.canExecute(command)) }
            for event in [RewardedBonusProviderEvent.loaded(old), .presented(old), .earned(old), .dismissed(old)] {
                XCTAssertEqual(bonus.receive(event), [])
            }
            XCTAssertEqual(bonus.state, .unavailable(.cancelled))
            XCTAssertNil(bonus.earnedToken)
            let retry = try token(in: bonus.requestBonus())
            XCTAssertNotEqual(retry, old)
        }
    }

    func testBackgroundingRejectsQueuedAndLateWorkAndForegroundDoesNotRetry() throws {
        for alreadyPresented in [false, true] {
            var bonus = ready()
            var provider = MockRewardedBonusProvider()
            let commands = bonus.requestBonus()
            let old = try token(in: commands)
            if alreadyPresented { drive(commands, bonus: &bonus, provider: &provider) }
            let cancellation = bonus.setForeground(false)
            XCTAssertEqual(cancellation, [.cancel(old)])
            drive(cancellation, bonus: &bonus, provider: &provider)
            XCTAssertFalse(bonus.canExecute(commands[0]))
            XCTAssertEqual(bonus.state, .unavailable(.backgrounded))
            for event in [RewardedBonusProviderEvent.loaded(old), .presented(old), .earned(old)] {
                bonus.receive(event)
            }
            XCTAssertNil(bonus.earnedToken)
            XCTAssertEqual(bonus.setForeground(true), [])
            XCTAssertEqual(bonus.state, .idle)
            XCTAssertNil(provider.presentedToken)
            bonus.receive(.earned(old))
            XCTAssertNil(bonus.earnedToken)
            XCTAssertNotEqual(try token(in: bonus.requestBonus()), old)
        }
    }

    func testWithdrawalInvalidatesPresentationAndOutstandingConsentApproval() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let oldRequest = bonus.consentRequest
        let old = try present(&bonus, provider: &provider)
        let cancellation = bonus.withdrawConsent()
        XCTAssertEqual(cancellation, [.cancel(old)])
        drive(cancellation, bonus: &bonus, provider: &provider)
        XCTAssertNotEqual(bonus.consentRequest, oldRequest)
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: oldRequest)
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.state, .unavailable(.consentDenied))
        XCTAssertEqual(bonus.requestBonus(), [])
        XCTAssertNil(bonus.earnedToken)
        bonus.beginConsentUpdate()
        XCTAssertEqual(bonus.state, .unavailable(.consentRequired))
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: bonus.consentRequest)
        XCTAssertEqual(bonus.state, .idle)
        XCTAssertNil(provider.presentedToken)
        XCTAssertNotEqual(try token(in: bonus.requestBonus()), old)
    }

    func testConsentRefreshInvalidatesQueuedPresentationAndOldGeneration() throws {
        var bonus = ready()
        let previousRequest = bonus.consentRequest
        let old = try token(in: bonus.requestBonus())
        let presentation = bonus.receive(.loaded(old))
        XCTAssertEqual(bonus.beginConsentUpdate(), [.cancel(old)])
        XCTAssertNotEqual(bonus.consentRequest.id, previousRequest.id)
        XCTAssertEqual(bonus.consentRequest.launchID, previousRequest.launchID)
        XCTAssertFalse(bonus.canExecute(presentation[0]))
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: previousRequest)
        bonus.receive(.presented(old))
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.state, .unavailable(.consentRequired))
        XCTAssertNil(bonus.earnedToken)
        bonus.updateReadiness(consent: .notRequired, audience: .eligible, for: bonus.consentRequest)
        XCTAssertTrue(bonus.canRequestBonus)
        let fresh = try token(in: bonus.requestBonus())
        XCTAssertNotEqual(fresh.consentRequestID, old.consentRequestID)
    }

    func testAudienceRestrictionCancelsAnAlreadyPresentedAttempt() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let old = try present(&bonus, provider: &provider)
        XCTAssertEqual(bonus.updateReadiness(consent: .allowed, audience: .restricted,
                                            for: bonus.consentRequest), [.cancel(old)])
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.state, .unavailable(.audienceRestricted))
        XCTAssertFalse(bonus.hasBlossomFrame)
        XCTAssertEqual(bonus.requestBonus(), [])
    }

    func testAlreadyEarnedFrameSurvivesWithdrawalBackgroundingAndFailure() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let earned = try present(&bonus, provider: &provider)
        bonus.receive(.earned(earned))
        bonus.receive(.presentationFailed(earned))
        XCTAssertEqual(bonus.state, .rewarded)
        XCTAssertEqual(bonus.earnedToken, earned)
        bonus.withdrawConsent()
        XCTAssertEqual(bonus.earnedToken, earned)
        bonus.setForeground(false)
        XCTAssertEqual(bonus.earnedToken, earned)
        bonus.setForeground(true)
        bonus.cancel()
        bonus.beginConsentUpdate()
        XCTAssertEqual(bonus.earnedToken, earned)
        XCTAssertTrue(bonus.hasBlossomFrame)
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: bonus.consentRequest)
        XCTAssertEqual(bonus.state, .rewarded)
        XCTAssertEqual(bonus.requestBonus(), [])
    }

    func testRestartingSameGardenClearsFrameAndRejectsPriorGardenCallbacks() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let old = try present(&bonus, provider: &provider)
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.beginGarden("orchard-1"), [.cancel(old)])
        XCTAssertFalse(bonus.hasBlossomFrame)
        XCTAssertNil(bonus.earnedToken)
        XCTAssertEqual(bonus.state, .idle)
        let fresh = try token(in: bonus.requestBonus())
        XCTAssertNotEqual(fresh.gardenSessionID, old.gardenSessionID)
        for event in [RewardedBonusProviderEvent.earned(old), .dismissed(old), .loaded(old)] {
            bonus.receive(event)
        }
        XCTAssertEqual(bonus.state, .loading(fresh))
        XCTAssertNil(bonus.earnedToken)
    }

    func testNewLaunchClearsFrameAndRequiresFreshConsentStatus() throws {
        var bonus = ready()
        var provider = MockRewardedBonusProvider()
        let previousRequest = bonus.consentRequest
        let old = try present(&bonus, provider: &provider)
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.beginLaunch(gardenID: "orchard-1"), [.cancel(old)])
        XCTAssertNotEqual(bonus.consentRequest.launchID, previousRequest.launchID)
        XCTAssertNotEqual(bonus.consentRequest.id, previousRequest.id)
        XCTAssertNil(bonus.earnedToken)
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: previousRequest)
        bonus.receive(.earned(old))
        XCTAssertEqual(bonus.state, .unavailable(.consentRequired))
        XCTAssertEqual(bonus.requestBonus(), [])
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: bonus.consentRequest)
        let fresh = try token(in: bonus.requestBonus())
        XCTAssertNotEqual(fresh.launchID, old.launchID)
    }

    func testNewCoordinatorCannotReuseAnotherLaunchReadinessOrReward() throws {
        var first = ready()
        let old = try token(in: first.requestBonus())
        var second = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: "orchard-1")
        second.updateReadiness(consent: .allowed, audience: .eligible, for: first.consentRequest)
        second.receive(.earned(old))
        XCTAssertEqual(second.state, .unavailable(.consentRequired))
        XCTAssertEqual(second.requestBonus(), [])
        XCTAssertNil(second.earnedToken)
    }

    func testMockCancellationCannotRemoveNewerAttemptAndDismissNeverEarns() throws {
        var first = ready()
        var second = ready()
        let old = try token(in: first.requestBonus())
        let current = try token(in: second.requestBonus())
        var provider = MockRewardedBonusProvider()
        XCTAssertEqual(provider.handle(.load(old)), [.loaded(old)])
        XCTAssertEqual(provider.handle(.load(current)), [.loaded(current)])
        XCTAssertEqual(provider.handle(.cancel(old)), [])
        XCTAssertEqual(provider.loadedToken, current)
        XCTAssertEqual(provider.handle(.present(current)), [.presented(current)])
        XCTAssertEqual(provider.handle(.cancel(old)), [])
        XCTAssertEqual(provider.presentedToken, current)
        XCTAssertEqual(provider.completePresentation(old), [])
        XCTAssertEqual(provider.dismissPresentation(current), [.dismissed(current)])
        XCTAssertEqual(provider.completePresentation(current), [])
    }
    #else
    func testReleaseRejectsMockConfigurationEvenWithEligibleReadiness() {
        var bonus = RewardedBonusCoordinator(configuration: .mockPreview, gardenID: "orchard-1")
        bonus.updateReadiness(consent: .allowed, audience: .eligible, for: bonus.consentRequest)
        XCTAssertFalse(RewardedBonusConfiguration.mockPreview.permitsMockPreview)
        XCTAssertEqual(bonus.state, .unavailable(.disabled))
        XCTAssertEqual(bonus.requestBonus(), [])
        XCTAssertFalse(bonus.canRequestBonus)
        XCTAssertNil(bonus.earnedToken)
    }
    #endif
}
