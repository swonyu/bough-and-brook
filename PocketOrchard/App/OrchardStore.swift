import SwiftUI
import AudioToolbox
import UIKit

@MainActor final class OrchardStore: ObservableObject {
    @Published var game: GameState?
    @Published var best: [String: Int] = [:]
    @Published var settings = GardenSettings() {
        didSet { if settings != oldValue && !suppressSettingsPersistence { persist() } }
    }
    @Published var welcomed = false
    @Published var nextSeed: UInt64 = 1
    @Published var saveIssue: String?
    private let storage: GardenSaveStorage
    private var suppressSettingsPersistence = true
    #if DEBUG
    let rewardedPreview = RewardedPreviewStore()
    #endif

    init() {
        let defaults: UserDefaults
        #if DEBUG
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        defaults = testing ? UserDefaults(suiteName: "local.saleh.boughandbrook.uitests")! : .standard
        #else
        defaults = .standard
        #endif
        storage = GardenSaveStorage(defaults: defaults)
        #if DEBUG
        if testing && !ProcessInfo.processInfo.arguments.contains("-keep-save") { storage.reset() }
        if testing && ProcessInfo.processInfo.arguments.contains("-qa-corrupt-save") {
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
            saveIssue = "The saved orchard could not be opened. Its original data is kept until you reset all progress. You can start a new orchard when you are ready."
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-skip-onboarding") { welcomed = true }
        let args = ProcessInfo.processInfo.arguments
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
            saveIssue = nil
        } catch { saveIssue = "Your orchard could not be saved. Please keep the app open and try again." }
    }
    func start(_ level: Level) {
        var fresh = snapshot()
        fresh.game = GameState(level: level)
        do {
            try storage.startNewOrchard(fresh)
            game = fresh.game
            #if DEBUG
            rewardedPreview.beginGarden(game?.level.id)
            #endif
            saveIssue = nil
        } catch { saveIssue = "This orchard could not be opened. Your saved garden is unchanged." }
    }
    func resetAllProgress() {
        suppressSettingsPersistence = true
        storage.reset()
        game = nil; best = [:]; settings = GardenSettings(); welcomed = false; nextSeed = 1; saveIssue = nil
        #if DEBUG
        rewardedPreview.beginGarden(nil)
        #endif
        suppressSettingsPersistence = false
        persist()
    }
    func unlocks(_ level: Level) -> Bool {
        guard let i = LevelCatalog.levels.firstIndex(where: { $0.id == level.id }) else { return true }
        return i == 0 || (best[LevelCatalog.levels[i - 1].id] ?? 0) >= LevelCatalog.levels[i - 1].target
    }
    var completed: Int { LevelCatalog.levels.filter { (best[$0.id] ?? 0) >= $0.target }.count }
    var totalStars: Int { LevelCatalog.levels.reduce(0) { $0 + $1.stars(for: best[$1.id] ?? 0) } }
    var nextLevel: Level { LevelCatalog.levels.first(where: { (best[$0.id] ?? 0) < $0.target }) ?? LevelCatalog.levels[0] }
    func feedback(success: Bool = false) {
        if settings.haptics {
            if success { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        }
        if settings.sound { AudioServicesPlaySystemSound(success ? 1057 : 1104) }
    }
    @discardableResult func harvest() -> Bool {
        guard game?.finish() == true, let game else { return false }
        best[game.level.id] = max(best[game.level.id] ?? 0, game.harvest.score)
        feedback(success: true); persist(); return true
    }
}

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
