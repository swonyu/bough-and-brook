import SwiftUI
#if canImport(UIKit)
import AudioToolbox
import UIKit
#endif
#if SWIFT_PACKAGE
import PocketOrchardCore
#endif

@MainActor final class OrchardStore: ObservableObject {
    @Published var game: GameState?
    @Published var best: [String: Int] = [:]
    @Published var settings = GardenSettings() {
        didSet { if settings != oldValue && !suppressSettingsPersistence { persist() } }
    }
    @Published var welcomed = false
    @Published var nextSeed: UInt64 = 1
    @Published var saveIssue: String?
    @Published private(set) var saveNotice: String?
    @Published private(set) var saveNeedsReload = false
    private let storage: GardenSaveStorage
    var canRetrySaving: Bool { !saveNeedsReload && !storage.recoveryPending }
    private var suppressSettingsPersistence = true
    #if DEBUG
    let rewardedPreview = RewardedPreviewStore()
    #endif

    init(defaults suppliedDefaults: UserDefaults? = nil,
         arguments: [String] = ProcessInfo.processInfo.arguments) {
        let defaults: UserDefaults
        #if DEBUG
        let testing = arguments.contains("-ui-testing")
        defaults = suppliedDefaults ?? (testing ? UserDefaults(suiteName: "local.saleh.boughandbrook.uitests")! : .standard)
        #else
        defaults = suppliedDefaults ?? .standard
        #endif
        storage = GardenSaveStorage(defaults: defaults)
        #if DEBUG
        if testing && !arguments.contains("-keep-save") { storage.reset() }
        if testing && arguments.contains("-qa-corrupt-save") {
            defaults.set(Data("broken save".utf8), forKey: GardenSaveStorage.defaultKey)
        }
        #endif
        switch storage.load() {
        case .empty:
            break
        case .loaded(let save):
            game = save.game; best = save.best; settings = save.settings
            welcomed = save.welcomed; nextSeed = save.nextSeed
        case .recoveryRequired:
            saveNotice = "Your previous orchard needs recovery. It will be protected before a new orchard replaces it."
            saveIssue = saveNotice
        }
        #if DEBUG
        if arguments.contains("-skip-onboarding") { welcomed = true }
        let args = arguments
        if let i = args.firstIndex(of: "-qa-level"), args.indices.contains(i + 1), let number = Int(args[i + 1]), (1...24).contains(number) {
            game = GameState(level: LevelCatalog.levels[number - 1]); welcomed = true
        }
        #endif
        suppressSettingsPersistence = false
        #if DEBUG
        rewardedPreview.beginGarden(game?.level.id)
        #endif
    }

    private func snapshot() -> GardenSave {
        GardenSave(game: game, best: best, settings: settings, welcomed: welcomed, nextSeed: nextSeed)
    }
    func persist() {
        guard !suppressSettingsPersistence, !storage.recoveryPending else { return }
        do {
            try storage.save(snapshot())
            saveIssue = nil; saveNotice = nil; saveNeedsReload = false
        } catch { reportSaveError(error) }
    }
    @discardableResult func start(_ level: Level) -> Bool {
        var fresh = snapshot()
        fresh.game = GameState(level: level)
        fresh.welcomed = true
        if level.id.hasPrefix("seed-"), let seed = UInt64(level.id.dropFirst(5)) {
            fresh.nextSeed = seed &+ 1
        }
        do {
            try storage.startNewOrchard(fresh)
            game = fresh.game; welcomed = fresh.welcomed; nextSeed = fresh.nextSeed
            #if DEBUG
            rewardedPreview.beginGarden(game?.level.id)
            #endif
            saveIssue = nil; saveNotice = nil; saveNeedsReload = false
            return true
        } catch {
            reportSaveError(error)
            return false
        }
    }
    @discardableResult func resetAllProgress() -> Bool {
        guard storage.reset() else {
            if storage.requiresReload {
                reportSaveError(GardenPersistenceError.storageChanged)
                return false
            }
            saveNotice = "The reset could not be completed. Keep this app open and try again; your current garden is still shown."
            saveIssue = saveNotice
            return false
        }
        suppressSettingsPersistence = true
        game = nil; best = [:]; settings = GardenSettings(); welcomed = false; nextSeed = 1
        saveIssue = nil; saveNotice = nil; saveNeedsReload = false
        #if DEBUG
        rewardedPreview.beginGarden(nil)
        #endif
        suppressSettingsPersistence = false
        return true
    }
    private func reportSaveError(_ error: Error) {
        let previousNotice = saveNotice
        if error as? GardenPersistenceError == .storageChanged {
            saveNeedsReload = true
            saveNotice = "Your saved orchard changed in another session. Reopen the app to load it. This session has not replaced it."
        } else if error as? GardenPersistenceError == .recoveryCopyFailed {
            saveNotice = "Your previous orchard could not be protected because recovery storage is full or unavailable. A new one has not been started. Keep the app open. Reset all local progress only if you want to erase every saved orchard."
        } else {
            saveNotice = "Your latest changes could not be saved. Keep the app open and try again."
        }
        // Keep the persistent notice, but do not reopen a dismissed modal after
        // every move or lifecycle save attempt in the same failure episode.
        if previousNotice != saveNotice { saveIssue = saveNotice }
    }
    func unlocks(_ level: Level) -> Bool {
        guard let i = LevelCatalog.levels.firstIndex(where: { $0.id == level.id }) else { return true }
        return i == 0 || (best[LevelCatalog.levels[i - 1].id] ?? 0) >= LevelCatalog.levels[i - 1].target
    }
    var completed: Int { LevelCatalog.levels.filter { (best[$0.id] ?? 0) >= $0.target }.count }
    var totalStars: Int { LevelCatalog.levels.reduce(0) { $0 + $1.stars(for: best[$1.id] ?? 0) } }
    var nextLevel: Level { LevelCatalog.levels.first(where: { (best[$0.id] ?? 0) < $0.target }) ?? LevelCatalog.levels[0] }
    func feedback(success: Bool = false) {
        #if canImport(UIKit)
        if settings.haptics {
            if success { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        }
        if settings.sound { AudioServicesPlaySystemSound(success ? 1057 : 1104) }
        #endif
    }
    @discardableResult func harvest() -> Bool {
        guard game?.finish() == true, let game else { return false }
        best[game.level.id] = max(best[game.level.id] ?? 0, game.harvest.score)
        feedback(success: true); persist(); return true
    }
}

#if os(iOS) && !SWIFT_PACKAGE
@main struct PocketOrchardApp: App {
    @StateObject private var store = OrchardStore()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            OrchardRoot().environmentObject(store)
                .tint(Garden.ink)
                .preferredColorScheme(.light)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { store.persist() }
                    #if DEBUG
                    if phase == .background { store.rewardedPreview.setForeground(false) }
                    else if phase == .active { store.rewardedPreview.setForeground(true) }
                    #endif
                }
        }
    }
}
#endif
