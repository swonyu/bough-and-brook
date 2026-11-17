#if DEBUG
import SwiftUI
#if SWIFT_PACKAGE
import PocketOrchardCore
#endif

/// Local development harness only. No SDK, advertising identifiers or networking.
/// Production has neither this type nor the launch-argument entry point.
@MainActor final class RewardedPreviewStore: ObservableObject {
    let isEnabled: Bool
    @Published private(set) var coordinator: RewardedBonusCoordinator
    @Published private(set) var availability: MockRewardedBonusProvider.Availability = .available
    private var provider = MockRewardedBonusProvider()

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        isEnabled = arguments.contains("-mock-rewarded-preview")
        coordinator = RewardedBonusCoordinator(configuration: isEnabled ? .mockPreview : .disabled)
    }

    var hasBlossomFrame: Bool { isEnabled && coordinator.hasBlossomFrame }
    var canRequest: Bool { isEnabled && coordinator.canRequestBonus }
    var presentationToken: RewardedBonusToken? {
        if case .presenting(let token) = coordinator.state { return token }
        return nil
    }
    var status: String {
        switch coordinator.state {
        case .idle: return "Ready for an optional local preview."
        case .loading: return "Preparing the local preview."
        case .presenting: return "Local preview open. You can close it without a reward."
        case .rewarded: return "Blossom frame added for this garden session."
        case .unavailable(let reason):
            switch reason {
            case .disabled: return "Reward previews are disabled."
            case .noGarden: return "Start or resume an orchard before trying this preview."
            case .consentRequired: return "Mock privacy status has not been refreshed."
            case .consentDenied: return "Mock permission withdrawn. Your orchard is still playable."
            case .audienceUnknown, .audienceRestricted: return "Audience readiness blocks this preview."
            case .backgrounded: return "Preview stopped when the app went into the background."
            case .offline: return "Offline simulation: no reward preview is available. Keep playing."
            case .noFill: return "No-fill simulation: no reward preview is available. Keep playing."
            case .loadFailure: return "The simulated request failed. You can retry or keep playing."
            case .presentationFailure: return "The simulated presentation failed. You can retry or keep playing."
            case .cancelled, .dismissed: return "Preview closed without a reward. Your orchard is unchanged."
            }
        }
    }

    func beginGarden(_ id: String?) { execute(coordinator.beginGarden(id)) }
    func setForeground(_ active: Bool) { execute(coordinator.setForeground(active)) }

    /// Synthetic values exercise the gate; this is not a consent form or an
    /// audience decision. The future UMP adapter must supply real reviewed status.
    func refreshMockPermission() {
        execute(coordinator.beginConsentUpdate())
        execute(coordinator.updateReadiness(consent: .allowed, audience: .eligible,
                                             for: coordinator.consentRequest))
    }
    func withdrawPermission() { execute(coordinator.withdrawConsent()) }
    func setAvailability(_ value: MockRewardedBonusProvider.Availability) {
        execute(coordinator.cancel())
        availability = value
        provider.availability = value
    }
    func request() { execute(coordinator.requestBonus()) }
    func cancel() { execute(coordinator.cancel()) }
    func finishPreview() {
        guard let token = presentationToken else { return }
        accept(provider.completePresentation(token))
    }
    func closePreview() {
        guard let token = presentationToken else { return }
        accept(provider.dismissPresentation(token))
    }

    private func accept(_ events: [RewardedBonusProviderEvent]) {
        for event in events { execute(coordinator.receive(event)) }
    }
    private func execute(_ initial: [RewardedBonusCommand]) {
        var commands = initial
        while !commands.isEmpty {
            let command = commands.removeFirst()
            guard coordinator.canExecute(command) else { continue }
            for event in provider.handle(command) {
                commands.append(contentsOf: coordinator.receive(event))
            }
        }
    }
}
#endif
