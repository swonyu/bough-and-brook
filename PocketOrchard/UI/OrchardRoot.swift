import SwiftUI
import UIKit

struct OrchardRoot: View {
    @EnvironmentObject private var store: OrchardStore
    @State private var playing = false
    @State private var settings = false
    @State private var help = false
    @State private var seedText = "1"
    @State private var seedIssue: String?
    @FocusState private var seedFocused: Bool
    @State private var pendingLevel: Level?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ZStack {
                Garden.cream.ignoresSafeArea()
                if !store.welcomed { welcome }
                else if playing, store.game != nil { PlayGarden(onHome: { playing = false }, onHelp: { help = true }) }
                else { home }
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { seedFocused = false }.accessibilityIdentifier("seed-keyboard-done")
                }
            }
            .onAppear {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-qa-level") { playing = true }
                #endif
            }
            .onChange(of: seedIssue) { _, issue in
                if let issue { UIAccessibility.post(notification: .announcement, argument: issue) }
            }
            .sheet(isPresented: $settings) { SettingsGarden() }
            .sheet(isPresented: $help) { GuideGarden() }
            .alert("Plant a different orchard?", isPresented: Binding(get: { pendingLevel != nil }, set: { if !$0 { pendingLevel = nil } })) {
                Button("Start new orchard", role: .destructive) { if let pendingLevel { performStart(pendingLevel) }; pendingLevel = nil }
                Button("Keep my current orchard", role: .cancel) { pendingLevel = nil }
            } message: { Text("This replaces your unfinished planting. Your best harvests stay saved.") }
            .alert("Save needs attention", isPresented: Binding(get: { store.saveIssue != nil }, set: { if !$0 { store.saveIssue = nil } })) {
                Button("OK") { store.saveIssue = nil }
            } message: { Text(store.saveIssue ?? "") }
        }
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 22) {
                Text("BOUGH & BROOK").font(.system(.caption, design: .rounded, weight: .bold)).tracking(4).padding(.top, 26)
                OrchardLandscape()
                VStack(spacing: 10) {
                    Text("A little space\nto grow.").font(.system(.largeTitle, design: .serif, weight: .bold)).multilineTextAlignment(.center)
                    Text("Turn a handful of tiny plots into\na flourishing orchard.").font(.body).multilineTextAlignment(.center).foregroundStyle(Garden.muted)
                }
                VStack(alignment: .leading, spacing: 16) {
                    welcomeRow("hand.tap", "Place & turn", "Tap an empty square. Rotate your two-part plot, then plant it.")
                    welcomeRow("sun.max", "Help trees thrive", "Every fruit tree needs nearby sunlight and a path to water.")
                    welcomeRow("basket", "Find your own rhythm", "Reach the harvest goal. Undo freely. There is no clock.")
                }.gardenCard()
                SaveNoticeGarden()
                if store.saveNotice != nil {
                    Button("Open garden settings") { settings = true }
                        .font(.headline).frame(minHeight: 44)
                        .accessibilityIdentifier("welcome-recovery-settings")
                }
                Button("Plant my first orchard") {
                    if store.start(LevelCatalog.levels[0]) { playing = true }
                }.buttonStyle(GardenButtonStyle()).accessibilityIdentifier("begin")
                Text("24 garden puzzles · endless seeded orchards").font(.footnote).foregroundStyle(Garden.muted)
            }.padding(24).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }.foregroundStyle(Garden.ink)
    }

    private func welcomeRow(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(Garden.muted) }
        }
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Label("YOUR POCKET GARDEN", systemImage: "leaf").font(.system(.caption, design: .rounded, weight: .bold)).tracking(1.4)
                    Spacer()
                    Button { settings = true } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }.accessibilityLabel("Settings").accessibilityIdentifier("settings")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Bough & Brook").font(.system(.largeTitle, design: .serif, weight: .bold)).accessibilityIdentifier("home-title")
                    Text("Small plots. Lovely possibilities.").font(.subheadline).foregroundStyle(Garden.muted)
                }
                OrchardLandscape(compact: true).background(Garden.paper, in: RoundedRectangle(cornerRadius: 26))
                SaveNoticeGarden()
                VStack(spacing: 12) {
                    if let game = store.game, !game.finished {
                        Button { playing = true } label: {
                            HStack { Image(systemName: "play.fill"); Text("Continue \(game.level.title)"); Spacer(); Image(systemName: "arrow.right") }
                        }.buttonStyle(GardenButtonStyle()).accessibilityIdentifier("continue")
                    } else {
                        Button { performStart(store.nextLevel) } label: { HStack { Text(store.completed == 24 ? "Visit the first orchard" : "Grow the next orchard"); Spacer(); Image(systemName: "arrow.right") } }
                            .buttonStyle(GardenButtonStyle()).accessibilityIdentifier("next-orchard")
                    }
                    HStack { Label("\(store.completed) / 24 harvested", systemImage: "basket"); Spacer(); Label("\(store.totalStars) / 72", systemImage: "star.fill") }
                        .font(.footnote).foregroundStyle(Garden.muted)
                }
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Text("The garden path").font(.system(.title2, design: .serif, weight: .bold)); Spacer(); Button { help = true } label: { Image(systemName: "questionmark.circle").frame(width: 44, height: 44) }.accessibilityLabel("How to play") }
                    ForEach(0..<4) { chapter in
                        VStack(alignment: .leading, spacing: 12) {
                            Text("0\(chapter + 1)  /  \(LevelCatalog.chapterTitles[chapter].uppercased())").font(.system(.caption, design: .rounded, weight: .bold)).tracking(1.4).foregroundStyle(Garden.muted)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 10) {
                                ForEach(LevelCatalog.levels.filter { $0.chapterIndex == chapter }) { level in
                                    levelCard(level)
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Label("The wandering orchard", systemImage: "shuffle").font(.system(.title3, design: .serif, weight: .bold))
                    Text("A fresh, solvable garden from a seed. Replay the same seed whenever you like.").font(.subheadline).foregroundStyle(Garden.muted)
                    HStack(alignment: .top) {
                        TextField("Seed", text: $seedText)
                            .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                            .focused($seedFocused)
                            .accessibilityLabel("Orchard seed")
                            .accessibilityHint("Enter digits from 0 to 18446744073709551615.")
                            .accessibilityIdentifier("seed")
                            .onChange(of: seedText) { _, _ in seedIssue = nil }
                        Button("Grow") { startSeed() }.font(.headline).frame(minWidth: 60, minHeight: 44).accessibilityIdentifier("grow-seed")
                    }
                    if let seedIssue {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.circle").foregroundStyle(Garden.coral).accessibilityHidden(true)
                            Text(seedIssue).fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("seed-error")
                        }.font(.subheadline).foregroundStyle(Garden.ink)
                    }
                    Button("Surprise me") { seedText = String(store.nextSeed); startSeed() }.font(.subheadline).frame(minHeight: 44)
                }.gardenCard()
                Text("Made for quiet moments. Play offline and keep your garden on this iPhone.").font(.footnote).foregroundStyle(Garden.muted).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }.padding(24).frame(maxWidth: 580).frame(maxWidth: .infinity)
        }.foregroundStyle(Garden.ink)
    }

    private func levelCard(_ level: Level) -> some View {
        let unlocked = store.unlocks(level)
        let index = (LevelCatalog.levels.firstIndex(where: { $0.id == level.id }) ?? 0) + 1
        let stars = level.stars(for: store.best[level.id] ?? 0)
        return Button {
            requestStart(level)
        } label: {
            VStack(spacing: 8) {
                HStack { Text(String(format: "%02d", index)).font(.system(.title2, design: .rounded, weight: .bold)); Spacer(); Image(systemName: unlocked ? "leaf" : "lock.fill").font(.caption) }
                Text(level.title).font(.system(.caption, design: .rounded, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading).lineLimit(typeSize.isAccessibilitySize ? nil : 2).fixedSize(horizontal: false, vertical: true).frame(minHeight: 32, alignment: .top)
                HStack(spacing: 3) { ForEach(0..<3) { i in Image(systemName: i < stars ? "star.fill" : "star").foregroundStyle(i < stars ? Garden.coral : Garden.muted.opacity(0.5)) } }.font(.caption2).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(12).background(unlocked ? Garden.paper : Garden.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: 17)).opacity(unlocked ? 1 : 0.55)
        }.buttonStyle(.plain).disabled(!unlocked)
            .accessibilityLabel("Orchard \(index), \(level.title), \(stars) of 3 stars\(unlocked ? "" : ", locked")")
            .accessibilityIdentifier("level-\(index)")
    }

    private func startSeed() {
        let entered = seedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty else {
            seedIssue = "Enter a seed before growing an orchard."
            return
        }
        guard entered.utf8.allSatisfy({ (48...57).contains($0) }), let seed = UInt64(entered) else {
            seedIssue = "Use digits only, from 0 to 18446744073709551615."
            return
        }
        seedIssue = nil
        seedText = String(seed)
        seedFocused = false
        requestStart(LevelCatalog.seeded(seed: seed))
    }
    private func requestStart(_ level: Level) {
        if let game = store.game, !game.finished, game.moveCount > 0 { pendingLevel = level }
        else { performStart(level) }
    }
    private func performStart(_ level: Level) {
        if store.start(level) { playing = true }
    }
}

struct SettingsGarden: View {
    @EnvironmentObject private var store: OrchardStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Feel & sound") {
                    Toggle("Gentle sounds", isOn: $store.settings.sound).accessibilityIdentifier("sound-toggle")
                    Toggle("Haptic feedback", isOn: $store.settings.haptics).accessibilityIdentifier("haptic-toggle")
                    Toggle("Reduce garden motion", isOn: $store.settings.reduceMotion).accessibilityIdentifier("motion-toggle")
                    Text("Your iPhone’s Reduce Motion setting is also respected.").font(.footnote)
                }
                Section("Your orchard") {
                    SaveNoticeGarden()
                    Text("Progress is saved automatically after every move. If a save fails, a notice stays visible until saving works again. No internet connection is needed.")
                    Text("\(store.completed) of 24 orchards harvested · \(store.totalStars) stars")
                }
                Section("Privacy") {
                    Text("Every orchard is playable offline. Your settings and garden progress stay on this iPhone. This version has no advertising, accounts, analytics, purchases, or network services.")
                    Text("Your iPhone’s system backup settings may include app data. Reset all local progress to remove your saved planting, harvest results, preferences, and recovery save from this app.")
                        .font(.footnote)
                }
                #if DEBUG
                if store.rewardedPreview.isEnabled {
                    Section("Local development preview") {
                        NavigationLink {
                            RewardedPreviewGarden(preview: store.rewardedPreview)
                        } label: {
                            Text("Optional reward preview")
                        }.accessibilityIdentifier("rewarded-preview")
                        Text("A local simulation. No real ad is shown and no network request is made.").font(.footnote)
                    }
                }
                #endif
                Section("About") { Text("Bough & Brook · 1.0"); Text("An original little garden puzzle. Art is drawn from simple shapes, with room for your imagination.").font(.subheadline) }
                Section { Button("Reset all local progress", role: .destructive) { confirmReset = true }.accessibilityIdentifier("reset-all") }
            }.navigationTitle("Garden settings").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { store.persist(); dismiss() } } }
                .onDisappear { store.persist() }
                .alert("Reset your whole garden?", isPresented: $confirmReset) {
                    Button("Reset all progress", role: .destructive) { if store.resetAllProgress() { dismiss() } }
                    Button("Cancel", role: .cancel) { }
                } message: { Text("This removes your saved planting, harvest stars, preferences, and any recovery save from this app. It cannot be undone.") }
        }.tint(Garden.ink)
    }
}

struct SaveNoticeGarden: View {
    @EnvironmentObject private var store: OrchardStore
    var body: some View {
        if let notice = store.saveNotice {
            VStack(alignment: .leading, spacing: 8) {
                Label("Save needs attention", systemImage: "exclamationmark.triangle").font(.headline)
                Text(notice).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if store.canRetrySaving {
                    Button("Try saving again") { store.persist() }
                        .font(.headline).frame(minHeight: 44)
                        .accessibilityIdentifier("retry-save")
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Garden.ink).padding(14)
                .background(Garden.paper, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("save-notice")
        }
    }
}

struct GuideGarden: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("A happy tree needs two things.").font(.system(.title, design: .serif, weight: .bold))
                    guide(.sun, "A sunny neighbor", "A sun lights the four squares beside it. Diagonals do not count.")
                    guide(.water, "A way to water", "Water reaches every tree in a connected group, as long as one tree touches a pond. A chain may bend.")
                    guide(.tree, "Fruit, then friendship", "A tree with sun and water gives 2 fruit. Each touching pair of productive trees adds 1 extra fruit.")
                    guide(.flower, "A little bonus", "Every flower beside a productive tree adds 1 fruit. One flower can help several trees.")
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Make it yours").font(.headline)
                        Text("Tap an empty square to preview a plot. Rotate to turn its second half. Plant when both squares fit. The basket shows what comes next. Tap a planted tree to see its sunlight, water, and flower bonuses.")
                        Text("Reach the goal, then harvest whenever you like. Keep planting for a silver or gold harvest. Undo and retry are always free.")
                        Text("Hint reveals one placement from a known solution. If your path differs, it offers a fresh start first.")
                    }.font(.body).gardenCard()
                }.padding(24).frame(maxWidth: 580).frame(maxWidth: .infinity)
            }.background(Garden.cream).foregroundStyle(Garden.ink).navigationTitle("Field notes").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
    private func guide(_ kind: CellKind, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 16) { OrchardGlyph(kind: kind, ripe: true).frame(width: 58, height: 64); VStack(alignment: .leading, spacing: 6) { Text(title).font(.headline); Text(body).foregroundStyle(Garden.muted) } }
    }
}
