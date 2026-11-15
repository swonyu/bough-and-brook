import Foundation

/// There is deliberately no production-enabled configuration or live provider.
public enum RewardedBonusConfiguration: Equatable, Sendable {
    case disabled
    case mockPreview

    public var permitsMockPreview: Bool {
        #if DEBUG
        return self == .mockPreview
        #else
        return false
        #endif
    }
}

/// These are provider-agnostic readiness results, not an audience self-declaration.
public enum RewardedBonusConsent: Equatable, Sendable {
    case unknown, allowed, notRequired, denied
}

public enum RewardedBonusAudience: Equatable, Sendable {
    case unknown, eligible, restricted
}

/// A result from an earlier launch or consent refresh cannot satisfy this request.
public struct RewardedBonusConsentRequest: Hashable, Sendable {
    public let id: UUID
    public let launchID: UUID

    fileprivate init(launchID: UUID) {
        id = UUID()
        self.launchID = launchID
    }
}

public struct RewardedBonusToken: Hashable, Sendable {
    public let id: UUID
    public let launchID: UUID
    public let consentRequestID: UUID
    public let gardenSessionID: UUID

    fileprivate init(launchID: UUID, consentRequestID: UUID, gardenSessionID: UUID) {
        id = UUID()
        self.launchID = launchID
        self.consentRequestID = consentRequestID
        self.gardenSessionID = gardenSessionID
    }
}

public enum RewardedBonusUnavailableReason: Equatable, Sendable {
    case disabled, noGarden, consentRequired, consentDenied
    case audienceUnknown, audienceRestricted, backgrounded
    case offline, noFill, loadFailure, presentationFailure, cancelled, dismissed
}

public enum RewardedBonusState: Equatable, Sendable {
    case unavailable(RewardedBonusUnavailableReason)
    case idle
    case loading(RewardedBonusToken)
    case presenting(RewardedBonusToken)
    case rewarded
}

public enum RewardedBonusCommand: Equatable, Sendable {
    case load(RewardedBonusToken)
    case present(RewardedBonusToken)
    case cancel(RewardedBonusToken)

    public var token: RewardedBonusToken {
        switch self {
        case .load(let token), .present(let token), .cancel(let token): return token
        }
    }
}

public enum RewardedBonusLoadFailure: Equatable, Sendable {
    case offline, noFill, loadFailure

    fileprivate var reason: RewardedBonusUnavailableReason {
        switch self {
        case .offline: return .offline
        case .noFill: return .noFill
        case .loadFailure: return .loadFailure
        }
    }
}

public enum RewardedBonusProviderEvent: Equatable, Sendable {
    case loaded(RewardedBonusToken)
    case loadFailed(RewardedBonusToken, RewardedBonusLoadFailure)
    case presented(RewardedBonusToken)
    case earned(RewardedBonusToken)
    case clicked(RewardedBonusToken)
    case dismissed(RewardedBonusToken)
    case presentationFailed(RewardedBonusToken)

    public var token: RewardedBonusToken {
        switch self {
        case .loaded(let token), .loadFailed(let token, _), .presented(let token),
             .earned(let token), .clicked(let token), .dismissed(let token),
             .presentationFailed(let token): return token
        }
    }
}

/// Command execution is explicit. No provider is initialized by the coordinator.
/// A future asynchronous adapter must deliver callbacks on the owning serial
/// executor and recheck canExecute immediately before running a queued command.
public protocol RewardedBonusProvider {
    mutating func handle(_ command: RewardedBonusCommand) -> [RewardedBonusProviderEvent]
}

/// Ephemeral, nonstackable cosmetic only. This type has no access to GameState,
/// scores, progression, hints, undo, storage, networking, or any advertising SDK.
/// All mutations must occur on one executor (the app uses its main actor).
public struct RewardedBonusCoordinator: Sendable {
    public static let rewardDescription = "Blossom frame for the current garden"

    public let configuration: RewardedBonusConfiguration
    public private(set) var state: RewardedBonusState
    public private(set) var gardenID: String?
    public private(set) var consentRequest: RewardedBonusConsentRequest
    public private(set) var earnedToken: RewardedBonusToken?
    public var hasBlossomFrame: Bool { earnedToken != nil }

    private var launchID: UUID
    private var gardenSessionID = UUID()
    private var consent: RewardedBonusConsent = .unknown
    private var audience: RewardedBonusAudience = .unknown
    private var isForeground = true
    private var activeToken: RewardedBonusToken?
    private var presentationHasStarted = false

    public init(configuration: RewardedBonusConfiguration = .disabled,
                gardenID: String? = nil) {
        let launchID = UUID()
        self.configuration = configuration
        self.launchID = launchID
        self.consentRequest = RewardedBonusConsentRequest(launchID: launchID)
        self.gardenID = gardenID
        self.state = .unavailable(.disabled)
        self.state = restingState()
    }

    public var canRequestBonus: Bool {
        blockingReason == nil && activeToken == nil && !hasBlossomFrame
    }

    /// Call only for a deliberate, informed user action. Readiness, foregrounding,
    /// a retryable failure, or a new garden never starts a request automatically.
    @discardableResult public mutating func requestBonus() -> [RewardedBonusCommand] {
        guard canRequestBonus else { return [] }
        let token = RewardedBonusToken(launchID: launchID,
                                      consentRequestID: consentRequest.id,
                                      gardenSessionID: gardenSessionID)
        activeToken = token
        presentationHasStarted = false
        state = .loading(token)
        return [.load(token)]
    }

    /// Check again when draining a queue: backgrounding or withdrawal may have
    /// invalidated commands since they were produced. Cancellation is idempotent.
    public func canExecute(_ command: RewardedBonusCommand) -> Bool {
        switch command {
        case .cancel: return true
        case .load(let token):
            return isCurrent(token) && state == .loading(token)
        case .present(let token):
            return isCurrent(token) && state == .presenting(token) && !presentationHasStarted
        }
    }

    @discardableResult public mutating func receive(
        _ event: RewardedBonusProviderEvent
    ) -> [RewardedBonusCommand] {
        let token = event.token
        guard isCurrent(token) else { return [] }
        switch event {
        case .loaded:
            guard state == .loading(token) else { return [] }
            state = .presenting(token)
            presentationHasStarted = false
            return [.present(token)]
        case .loadFailed(_, let failure):
            guard state == .loading(token) else { return [] }
            endAttempt(reason: failure.reason)
        case .presented:
            guard state == .presenting(token), !presentationHasStarted else { return [] }
            presentationHasStarted = true
        case .earned:
            guard state == .presenting(token), presentationHasStarted,
                  earnedToken == nil else { return [] }
            earnedToken = token
            // Keep the presentation active until dismissal. Further earned
            // callbacks cannot replace or stack this current-garden entitlement.
        case .clicked:
            break
        case .dismissed:
            guard state == .presenting(token) else { return [] }
            endAttempt(reason: .dismissed)
        case .presentationFailed:
            guard state == .presenting(token) else { return [] }
            endAttempt(reason: .presentationFailure)
        }
        return []
    }

    /// Both statuses must come from this launch's current readiness request.
    /// The mock UI supplies clearly synthetic values; it must not ask the player
    /// to self-declare eligibility. A future provider needs a reviewed adapter.
    @discardableResult public mutating func updateReadiness(
        consent: RewardedBonusConsent, audience: RewardedBonusAudience,
        for request: RewardedBonusConsentRequest
    ) -> [RewardedBonusCommand] {
        guard request == consentRequest else { return [] }
        guard self.consent != consent || self.audience != audience else { return [] }
        let commands = invalidateAttempt()
        self.consent = consent
        self.audience = audience
        state = restingState()
        return commands
    }

    /// A launch never trusts cached readiness or a prior launch's cosmetic.
    @discardableResult public mutating func beginLaunch(
        gardenID: String? = nil
    ) -> [RewardedBonusCommand] {
        let commands = invalidateAttempt()
        launchID = UUID()
        consentRequest = RewardedBonusConsentRequest(launchID: launchID)
        consent = .unknown
        audience = .unknown
        isForeground = true
        self.gardenID = gardenID
        gardenSessionID = UUID()
        earnedToken = nil
        state = restingState()
        return commands
    }

    /// Call for each deliberately started/restarted garden, even the same level.
    /// Ordinary moves, undo, hints, harvest, and returning to a screen do not call it.
    @discardableResult public mutating func beginGarden(
        _ gardenID: String?
    ) -> [RewardedBonusCommand] {
        let commands = invalidateAttempt()
        self.gardenID = gardenID
        gardenSessionID = UUID()
        earnedToken = nil
        state = restingState()
        return commands
    }

    @discardableResult public mutating func beginConsentUpdate() -> [RewardedBonusCommand] {
        let commands = invalidateAttempt()
        consentRequest = RewardedBonusConsentRequest(launchID: launchID)
        consent = .unknown
        audience = .unknown
        state = restingState()
        return commands
    }

    @discardableResult public mutating func withdrawConsent() -> [RewardedBonusCommand] {
        let commands = invalidateAttempt()
        // Invalidate even an already outstanding readiness callback.
        consentRequest = RewardedBonusConsentRequest(launchID: launchID)
        consent = .denied
        state = restingState()
        return commands
    }

    /// The app should pass false for actual backgrounding, not merely an inactive
    /// phase caused by presenting a sheet. A future full-screen SDK adapter must
    /// handle its own scene transitions without treating presentation as consent.
    @discardableResult public mutating func setForeground(
        _ foreground: Bool
    ) -> [RewardedBonusCommand] {
        guard foreground != isForeground else { return [] }
        let commands = foreground ? [] : invalidateAttempt()
        isForeground = foreground
        state = restingState()
        return commands
    }

    @discardableResult public mutating func cancel() -> [RewardedBonusCommand] {
        guard activeToken != nil else { return [] }
        let commands = invalidateAttempt()
        state = restingState()
        if blockingReason == nil && !hasBlossomFrame { state = .unavailable(.cancelled) }
        return commands
    }

    private var blockingReason: RewardedBonusUnavailableReason? {
        guard configuration.permitsMockPreview else { return .disabled }
        guard isForeground else { return .backgrounded }
        guard let gardenID, !gardenID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return .noGarden }
        switch consent {
        case .unknown: return .consentRequired
        case .denied: return .consentDenied
        case .allowed, .notRequired: break
        }
        switch audience {
        case .unknown: return .audienceUnknown
        case .restricted: return .audienceRestricted
        case .eligible: return nil
        }
    }

    private func restingState() -> RewardedBonusState {
        if let reason = blockingReason { return .unavailable(reason) }
        return hasBlossomFrame ? .rewarded : .idle
    }

    private func isCurrent(_ token: RewardedBonusToken) -> Bool {
        blockingReason == nil && activeToken == token &&
        token.launchID == launchID && token.consentRequestID == consentRequest.id &&
        token.gardenSessionID == gardenSessionID
    }

    private mutating func invalidateAttempt() -> [RewardedBonusCommand] {
        let previous = activeToken
        activeToken = nil
        presentationHasStarted = false
        return previous.map { [.cancel($0)] } ?? []
    }

    private mutating func endAttempt(reason: RewardedBonusUnavailableReason) {
        activeToken = nil
        presentationHasStarted = false
        state = restingState()
        if blockingReason == nil && !hasBlossomFrame { state = .unavailable(reason) }
    }
}

#if DEBUG
/// Deterministic, manual preview. It contains no timers, SDK, identifiers, files,
/// accounts, telemetry, or network requests and is absent from Release builds.
public struct MockRewardedBonusProvider: RewardedBonusProvider, Sendable {
    public enum Availability: Hashable, Sendable {
        case available, offline, noFill, loadFailure, presentationFailure
    }

    public var availability: Availability
    public private(set) var loadedToken: RewardedBonusToken?
    public private(set) var presentedToken: RewardedBonusToken?

    public init(availability: Availability = .available) {
        self.availability = availability
    }

    public mutating func handle(
        _ command: RewardedBonusCommand
    ) -> [RewardedBonusProviderEvent] {
        switch command {
        case .load(let token):
            loadedToken = nil
            presentedToken = nil
            switch availability {
            case .available, .presentationFailure:
                loadedToken = token
                return [.loaded(token)]
            case .offline: return [.loadFailed(token, .offline)]
            case .noFill: return [.loadFailed(token, .noFill)]
            case .loadFailure: return [.loadFailed(token, .loadFailure)]
            }
        case .present(let token):
            guard loadedToken == token else { return [.presentationFailed(token)] }
            loadedToken = nil
            guard availability == .available else { return [.presentationFailed(token)] }
            presentedToken = token
            return [.presented(token)]
        case .cancel(let token):
            if loadedToken == token { loadedToken = nil }
            if presentedToken == token { presentedToken = nil }
            return []
        }
    }

    /// Only the clearly labeled manual completion path emits earned.
    public mutating func completePresentation(
        _ token: RewardedBonusToken
    ) -> [RewardedBonusProviderEvent] {
        guard presentedToken == token else { return [] }
        presentedToken = nil
        return [.earned(token), .dismissed(token)]
    }

    public mutating func dismissPresentation(
        _ token: RewardedBonusToken
    ) -> [RewardedBonusProviderEvent] {
        guard presentedToken == token else { return [] }
        presentedToken = nil
        return [.dismissed(token)]
    }

    public func clickPresentation(
        _ token: RewardedBonusToken
    ) -> [RewardedBonusProviderEvent] {
        guard presentedToken == token else { return [] }
        return [.clicked(token)]
    }
}
#endif
