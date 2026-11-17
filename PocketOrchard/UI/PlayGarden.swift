import SwiftUI
import UIKit

struct PlayGarden: View {
    @EnvironmentObject private var store: OrchardStore
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var anchor: Position?
    @State private var inspectedTree: Position?
    @State private var focusBoardRequest = 0
    @State private var message = "Tap a square to preview your first plot."
    @State private var confirmRetry = false
    @State private var confirmHint = false
    let onHome: () -> Void
    let onHelp: () -> Void
    private var game: GameState { store.game! }
    private var quietMotion: Bool { systemReduceMotion || store.settings.reduceMotion }
    private var validPreview: Bool { anchor.map { game.canPlace(at: $0) == .placed } ?? false }
    private var scoreLayout: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline)) }
    private var controlLayout: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10)) }
    private var trayHeaderLayout: AnyLayout { typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 8)) }

    var body: some View {
        GeometryReader { geometry in
            let boardSide = min(min(360, geometry.size.height - 16), (geometry.size.width - 52) * 0.47)
            let minimumBoardSide = CGFloat(game.level.size * 44 + (game.level.size - 1) * 5 + 18)
            let splitLandscape = geometry.size.width > geometry.size.height
                && !typeSize.isAccessibilitySize && typeSize <= .xxLarge
                && boardSide >= minimumBoardSide && geometry.size.width - boardSide - 52 >= 260
            let fixedControls = !typeSize.isAccessibilitySize
                && (geometry.size.height >= 500 || typeSize <= .xxLarge)
            let standardPortrait = geometry.size.width < geometry.size.height && typeSize <= .large
                && geometry.size.width - 40 >= minimumBoardSide
            let compactPortrait = standardPortrait && geometry.size.height < 700
            let portraitBoardSide: CGFloat? = standardPortrait
                ? min(geometry.size.width - 40, max(minimumBoardSide, compactPortrait ? 258 : geometry.size.height - 474))
                : nil
            if splitLandscape {
                landscapeGarden(boardSide: boardSide)
            } else {
                portraitGarden(fixedControls: fixedControls, compact: compactPortrait, boardSide: portraitBoardSide)
            }
        }.foregroundStyle(Garden.ink)
            .onChange(of: message) { _, value in UIAccessibility.post(notification: .announcement, argument: value) }
            .onChange(of: game.level.id) { _, _ in inspectedTree = nil }
            .onChange(of: game.moveCount) { _, _ in inspectedTree = nil }
            .alert("Start this orchard again?", isPresented: $confirmRetry) {
                Button("Start fresh", role: .destructive) { retry() }
                Button("Keep growing", role: .cancel) { }
            } message: { Text("Your best harvest stays saved.") }
            .alert("Follow a fresh garden path?", isPresented: $confirmHint) {
                Button("Restart with a hint", role: .destructive) { retry(); showHint() }
                Button("Keep my path", role: .cancel) { }
            } message: { Text("This hint uses a known solution. Start fresh to see its next plot.") }
    }

    private func portraitGarden(fixedControls: Bool, compact: Bool, boardSide: CGFloat?) -> some View {
        VStack(spacing: 0) {
            topBar.padding(.horizontal, 20).padding(.bottom, 4)
            gardenScroll(showBoard: true, fullControls: !fixedControls, compact: compact, boardSide: boardSide, showFeedback: !fixedControls)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if fixedControls && !game.isWon {
                compactControls(showFeedback: true).padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
                    .frame(maxWidth: 530).frame(maxWidth: .infinity)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func landscapeGarden(boardSide: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 20) {
            board.frame(width: boardSide).frame(maxHeight: .infinity)
            VStack(spacing: 6) {
                topBar
                gardenScroll(showBoard: false, fullControls: false, compact: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !game.isWon { compactControls(showFeedback: false) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func gardenScroll(showBoard: Bool, fullControls: Bool, compact: Bool = false, boardSide: CGFloat? = nil, showFeedback: Bool = true) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: compact ? 8 : 16) {
                    heading(compact: compact).id("garden-heading")
                    SaveNoticeGarden()
                    scoreCard(compact: compact, stackedLegend: !showBoard || typeSize > .large)
                    if showBoard {
                        board.frame(maxWidth: boardSide ?? .infinity).frame(maxWidth: .infinity).id("garden-board")
                    }
                    if let inspectedTree, let status = game.harvest.trees[inspectedTree] {
                        treeInspection(at: inspectedTree, status: status).id("tree-details")
                    }
                    if game.isWon {
                        victory.id("harvest-result")
                    } else {
                        if fullControls {
                            if let plot = game.currentPlot { plotTray(plot) }
                            else { Text("Every plot is planted.").font(.headline).foregroundStyle(Garden.muted) }
                        }
                        if showFeedback { gardenFeedback(compact: false) }
                        if game.canHarvest {
                            Button { _ = store.harvest(); anchor = nil } label: {
                                Label("Harvest \(game.harvest.score) fruit", systemImage: "basket.fill")
                            }.buttonStyle(GardenButtonStyle()).accessibilityIdentifier("harvest")
                        } else if game.isOutOfMoves {
                            VStack(spacing: 8) {
                                Text("A little room to rethink").font(.system(.title3, design: .serif, weight: .bold))
                                Text("\(game.harvest.score) of \(game.level.target) fruit. Undo a plot or start fresh. Every garden teaches you something.")
                                    .font(.subheadline).multilineTextAlignment(.center)
                            }.gardenCard().accessibilityIdentifier("out-of-moves")
                        }
                        if fullControls { actions }
                        else if game.remainingMoves > 1 { upcomingPlots.gardenCard() }
                        Text(game.level.subtitle).font(.footnote).foregroundStyle(Garden.muted)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                    }
                }.padding(.horizontal, showBoard ? 20 : 0).padding(.top, compact ? 4 : 8).padding(.bottom, 20)
                    .frame(maxWidth: showBoard ? 530 : .infinity).frame(maxWidth: .infinity)
            }.accessibilityIdentifier("garden-scroll")
                .onChange(of: game.level.id) { _, _ in scroll(to: "garden-heading", in: proxy) }
                .onChange(of: game.finished) { _, finished in
                    scroll(to: finished ? "harvest-result" : "garden-heading", in: proxy)
                }
                .onChange(of: inspectedTree) { _, position in
                    if position != nil { scroll(to: "tree-details", in: proxy) }
                }
                .onChange(of: focusBoardRequest) { _, _ in
                    if showBoard { scroll(to: "garden-board", in: proxy) }
                }
        }
    }

    private func scroll(to id: String, in proxy: ScrollViewProxy) {
        if quietMotion { proxy.scrollTo(id, anchor: .top) }
        else { withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .top) } }
    }

    private func gardenFeedback(compact: Bool) -> some View {
        Text(compact && inspectedTree != nil ? "Tree details are open below the board." : message)
            .font(compact ? .footnote : .subheadline).foregroundStyle(Garden.muted)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("garden-message")
    }

    private func compactControls(showFeedback: Bool) -> some View {
        VStack(spacing: 6) {
            if showFeedback { gardenFeedback(compact: true) }
            if let plot = game.currentPlot {
                HStack(spacing: 8) {
                    HStack(spacing: 1) {
                        OrchardGlyph(kind: plot.first, ripe: true)
                        Image(systemName: arrowSymbol).font(.caption2.weight(.bold))
                        OrchardGlyph(kind: plot.second, ripe: true)
                    }.frame(width: 65, height: 28).accessibilityHidden(true)
                    Text("\(plot.title) · second half \(game.rotation.title.lowercased())")
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("rotation-label")
                }
                plantingControls(compact: true)
            } else {
                Text("Every plot is planted.").font(.caption).foregroundStyle(Garden.muted)
            }
            actions
        }.padding(.horizontal, 12).padding(.vertical, 8)
            .background(Garden.paper, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Garden.ink.opacity(0.12), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("planting-dock")
    }

    private var topBar: some View {
        HStack {
            Button(action: onHome) { Label("Garden", systemImage: "chevron.left").font(.subheadline.weight(.semibold)).frame(minHeight: 44) }.accessibilityIdentifier("garden-home")
            Spacer()
            Button(action: onHelp) { Image(systemName: "book.closed").frame(width: 44, height: 44) }.accessibilityLabel("Field notes: how to play").accessibilityIdentifier("field-notes")
        }.padding(.top, 5)
    }
    private func heading(compact: Bool) -> some View {
        VStack(spacing: compact ? 3 : 5) {
            Text(game.level.id.hasPrefix("seed") ? "THE WANDERING ORCHARD" : game.level.chapterTitle.uppercased())
                .font(.system(.footnote, design: .rounded, weight: .bold)).tracking(2).foregroundStyle(Garden.muted)
            Text(game.level.title).font(.system(compact ? .title3 : .title, design: .serif, weight: .bold)).multilineTextAlignment(.center).accessibilityIdentifier("level-title")
        }
    }
    private func scoreCard(compact: Bool, stackedLegend: Bool) -> some View {
        let remainingLayout = compact
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4))
            : AnyLayout(VStackLayout(alignment: .trailing, spacing: 3))
        let legendLayout = stackedLegend
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return VStack(spacing: compact ? 6 : 10) {
            scoreLayout {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(game.harvest.score)").font(.system(compact ? .title3 : .largeTitle, design: .rounded, weight: .bold)).contentTransition(.numericText())
                    Text("/ \(game.level.target) fruit").font(.subheadline)
                }.accessibilityElement(children: .ignore).accessibilityLabel("Harvest \(game.harvest.score) of \(game.level.target) fruit").accessibilityIdentifier("score")
                if !typeSize.isAccessibilitySize { Spacer() }
                remainingLayout {
                    Text("\(game.remainingMoves)").font(.system(compact ? .subheadline : .title2, design: .rounded, weight: .bold))
                    Text("plots left").font(.caption)
                }.accessibilityElement(children: .combine).accessibilityIdentifier("plots-left")
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Garden.ink.opacity(0.08))
                    Capsule().fill(game.canHarvest || game.isWon ? Garden.green : Garden.gold).frame(width: geo.size.width * min(1, Double(game.harvest.score) / Double(game.level.target)))
                }
            }.frame(height: compact ? 4 : 6).accessibilityHidden(true)
            legendLayout {
                scoringLegend
                if !stackedLegend { Spacer(minLength: 8) }
                medalLegend
            }
        }.padding(compact ? 10 : 16).background(Garden.paper, in: RoundedRectangle(cornerRadius: 22))
    }
    private var scoringLegend: some View {
        Text("Fruit \(game.harvest.fruit) · Flowers +\(game.harvest.flowerBonus) · Chains +\(game.harvest.chainBonus)")
            .font(.caption).foregroundStyle(Garden.muted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("\(game.harvest.fruit) tree fruit, \(game.harvest.flowerBonus) flower bonus, \(game.harvest.chainBonus) chain bonus")
    }
    private var medalLegend: some View {
        Text("Silver \(game.level.silverTarget) · Gold \(game.level.goldTarget)")
            .font(.footnote).foregroundStyle(Garden.muted).fixedSize(horizontal: false, vertical: true)
    }

    private var board: some View {
        let report = game.harvest
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: game.level.size), spacing: 5) {
            ForEach(0..<(game.level.size * game.level.size), id: \.self) { i in
                let p = Position(i / game.level.size, i % game.level.size)
                let kind = game.cell(at: p)
                let ghost = ghostKind(at: p)
                Button {
                    if kind == .tree, let status = report.trees[p] {
                        anchor = nil
                        inspectedTree = p
                        message = treeSummary(at: p, status: status)
                        store.feedback()
                        return
                    }
                    guard !game.finished else { return }
                    inspectedTree = nil
                    anchor = p
                    message = game.canPlace(at: p) == .placed ? "Both squares fit. Plant this plot, or rotate to explore." : game.canPlace(at: p).message
                    store.feedback()
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 12).fill(cellBackground(kind, ghost: ghost != nil))
                        if let kind = kind ?? ghost {
                            OrchardGlyph(kind: kind, ripe: report.trees[p]?.productive ?? false)
                                .padding(5).opacity(game.cell(at: p) == nil ? 0.55 : 1)
                            if kind == .tree, game.cell(at: p) != nil {
                                HStack(spacing: 2) {
                                    Image(systemName: report.trees[p]?.sunlit == true ? "sun.max.fill" : "sun.max")
                                    Image(systemName: report.trees[p]?.watered == true ? "drop.fill" : "drop")
                                }.font(.system(size: 10, weight: .bold)).foregroundStyle(Garden.ink).padding(3).background(Garden.paper.opacity(0.90), in: Capsule()).padding(2)
                            }
                        } else {
                            Circle().fill(Garden.ink.opacity(0.09)).frame(width: 4, height: 4).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        if anchor == p { Image(systemName: "1.circle.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Garden.ink).background(Garden.paper, in: Circle()).padding(3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
                    }.aspectRatio(1, contentMode: .fit)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(ghost != nil ? (validPreview ? Garden.green : Garden.coral) : Garden.ink.opacity(0.09), style: StrokeStyle(lineWidth: ghost != nil ? 2 : 1, dash: ghost != nil ? [4, 3] : [])))
                        .overlay {
                            if inspectedTree == p { RoundedRectangle(cornerRadius: 12).stroke(Garden.ink, lineWidth: 3) }
                        }
                }.buttonStyle(.plain)
                    .accessibilityLabel(cellLabel(p, kind: kind, status: report.trees[p]))
                    .accessibilityValue(previewDescription(at: p))
                    .accessibilityAddTraits(anchor == p || inspectedTree == p ? .isSelected : [])
                    .accessibilityHint(kind == .tree ? "Inspect this tree’s sunlight, water, and harvest." : game.finished ? "Harvested orchard" : kind == nil ? "Select the first square of your plot" : "Occupied square. Choose two empty neighboring squares to plant.")
                    .disabled(game.finished && kind != .tree)
                    .accessibilityIdentifier("cell-\(p.row)-\(p.column)")
            }
        }.padding(9).background(Color(red: 0.85, green: 0.87, blue: 0.70), in: RoundedRectangle(cornerRadius: 23))
            .overlay(RoundedRectangle(cornerRadius: 23).stroke(Garden.green.opacity(0.13), lineWidth: 1))
            .animation(quietMotion ? nil : .easeInOut(duration: 0.24), value: game.moveCount)
            .rewardedGardenDecoration(store)
            .accessibilityIdentifier("orchard-board")
    }
    private func cellBackground(_ kind: CellKind?, ghost: Bool) -> Color {
        if ghost { return validPreview ? Garden.paper : Garden.coral.opacity(0.15) }
        switch kind { case .sun: return Color(red: 0.98, green: 0.90, blue: 0.67); case .water: return Color(red: 0.74, green: 0.86, blue: 0.84); case .tree: return Color(red: 0.86, green: 0.90, blue: 0.72); case .flower: return Color(red: 0.97, green: 0.87, blue: 0.75); case .rock: return Color(red: 0.80, green: 0.81, blue: 0.70); case nil: return Color(red: 0.94, green: 0.94, blue: 0.83) }
    }
    private func ghostKind(at p: Position) -> CellKind? {
        guard let anchor, let plot = game.currentPlot, !game.finished else { return nil }
        if anchor == p { return plot.first }
        let d = game.rotation.offset
        return anchor.offset(d.0, d.1) == p ? plot.second : nil
    }
    private func cellLabel(_ p: Position, kind: CellKind?, status: TreeStatus?) -> String {
        var label = "Row \(p.row + 1), column \(p.column + 1), \(kind?.title ?? "empty")"
        if let status { label += ", \(status.sunlit ? "sunlit" : "needs sun"), \(status.watered ? "watered" : "needs water"), \(status.flowers) flowers" }
        if anchor == p { label += ", selected for planting" }
        if inspectedTree == p { label += ", inspecting tree" }
        return label
    }
    private func previewDescription(at p: Position) -> String {
        guard let anchor, let plot = game.currentPlot, ghostKind(at: p) != nil else { return "" }
        let d = game.rotation.offset, second = anchor.offset(d.0, d.1)
        return "Preview: \(plot.first.title) at row \(anchor.row + 1), column \(anchor.column + 1); \(plot.second.title) at row \(second.row + 1), column \(second.column + 1). \(validPreview ? "Both squares fit." : game.canPlace(at: anchor).message)"
    }

    private func treeSummary(at position: Position, status: TreeStatus) -> String {
        let sunlight = status.sunlit ? "Sun reaches this tree." : "Needs a neighboring sun."
        let water = status.watered ? "Connected to water." : "Needs a tree path to water."
        let growth = status.productive ? "Growing 2 fruit and \(status.flowers) flower bonus." : "\(status.flowers) neighboring flowers will add fruit when this tree is healthy."
        return "\(sunlight) \(water) \(growth)"
    }
    private func treeInspection(at position: Position, status: TreeStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("Tree · row \(position.row + 1), column \(position.column + 1)")
                    .font(.headline).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button {
                    // Closing the detail card must not expand the fixed dock with
                    // the full explanation that was announced when the tree opened.
                    message = game.isWon ? "This orchard is harvested."
                        : game.canHarvest ? "Your orchard is ready to harvest."
                        : game.isOutOfMoves ? "Every plot is planted. Undo or retry to explore."
                        : "Tap an empty square to preview your next plot."
                    inspectedTree = nil
                    focusBoardRequest &+= 1
                } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Close tree details").accessibilityIdentifier("close-tree-inspection")
            }
            Text(treeSummary(at: position, status: status))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tree-inspection")
            Text("Each touching pair of productive trees adds one shared fruit.")
                .font(.footnote).foregroundStyle(Garden.muted)
        }.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            .gardenCard().accessibilityElement(children: .contain).accessibilityIdentifier("tree-inspection-card")
    }

    private func plotTray(_ plot: Plot) -> some View {
        VStack(spacing: 12) {
            trayHeaderLayout {
                VStack(alignment: .leading, spacing: 3) {
                    Text("PLANT NEXT").font(.system(.caption2, design: .rounded, weight: .bold)).tracking(1.5).foregroundStyle(Garden.muted)
                    Text(plot.title).font(.system(.headline, design: .rounded))
                    Text("Second half: \(game.rotation.title.lowercased())").font(.caption).foregroundStyle(Garden.muted).accessibilityIdentifier("rotation-label")
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                HStack(spacing: 1) {
                    OrchardGlyph(kind: plot.first, ripe: true)
                    Image(systemName: arrowSymbol).font(.caption.weight(.bold))
                    OrchardGlyph(kind: plot.second, ripe: true)
                }.frame(width: 100, height: 47).accessibilityHidden(true)
            }
            plantingControls(compact: false)
            if game.remainingMoves > 1 { upcomingPlots }
        }.padding(16).background(Garden.paper, in: RoundedRectangle(cornerRadius: 22))
    }

    private func plantingControls(compact: Bool) -> some View {
        controlLayout {
            Button {
                store.game?.rotation = game.rotation.next
                store.persist()
                store.feedback()
                if let anchor {
                    message = game.canPlace(at: anchor) == .placed ? "Both squares fit. Ready to plant." : game.canPlace(at: anchor).message
                }
            } label: { Label("Rotate", systemImage: "rotate.right").frame(minHeight: compact ? 20 : 24) }
                .buttonStyle(GardenButtonStyle(filled: false, compact: compact)).accessibilityIdentifier("rotate")
            Button { plant() } label: { Label("Plant", systemImage: "plus").frame(minHeight: compact ? 20 : 24) }
                .buttonStyle(GardenButtonStyle(compact: compact))
                .disabled(!validPreview).accessibilityIdentifier("plant")
        }
    }

    private var upcomingPlots: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Coming next").font(.caption).foregroundStyle(Garden.muted)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(game.level.deck.dropFirst(game.moveCount + 1).enumerated()), id: \.offset) { index, next in
                        HStack(alignment: .top, spacing: 10) {
                            HStack(spacing: 0) { OrchardGlyph(kind: next.first); OrchardGlyph(kind: next.second) }
                                .frame(width: 64, height: 36).accessibilityHidden(true)
                            Text("\(index + 1). \(next.title)").font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        }.accessibilityElement(children: .ignore).accessibilityLabel("Upcoming plot \(index + 1): \(next.title)")
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(game.level.deck.dropFirst(game.moveCount + 1).enumerated()), id: \.offset) { index, next in
                            HStack(spacing: 0) { OrchardGlyph(kind: next.first); OrchardGlyph(kind: next.second) }
                                .frame(width: 42, height: 23).padding(3).background(Garden.cream, in: RoundedRectangle(cornerRadius: 6))
                                .accessibilityElement(children: .ignore).accessibilityLabel("Upcoming plot \(index + 1): \(next.title)")
                        }
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("upcoming-plots")
    }
    private var arrowSymbol: String { switch game.rotation { case .east: "arrow.right"; case .south: "arrow.down"; case .west: "arrow.left"; case .north: "arrow.up" } }
    private var actions: some View {
        controlLayout {
            Button { if store.game?.undo() == true { anchor = nil; message = "One plot lifted. Try a new possibility."; store.persist(); store.feedback() } } label: { Label("Undo", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.disabled(game.moveCount == 0).accessibilityIdentifier("undo")
            Button { hint() } label: { Label("Hint", systemImage: "lightbulb").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("hint")
            Button { confirmRetry = true } label: { Label("Retry", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("retry")
        }.font(.subheadline.weight(.medium)).buttonStyle(GardenActionButtonStyle())
    }
    private var victory: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) { ForEach(0..<3) { i in Image(systemName: i < game.level.stars(for: game.harvest.score) ? "star.fill" : "star").foregroundStyle(Garden.medal).font(.title) } }.accessibilityLabel("\(game.level.stars(for: game.harvest.score)) of 3 harvest stars")
            Text("A lovely harvest.").font(.system(.title, design: .serif, weight: .bold))
            Text("\(game.harvest.productiveTrees) happy trees. \(game.harvest.score) fruit.\nA little care goes a long way.").font(.body).multilineTextAlignment(.center).foregroundStyle(Garden.muted)
            if let i = LevelCatalog.levels.firstIndex(where: { $0.id == game.level.id }), i + 1 < LevelCatalog.levels.count {
                Button("Next orchard") {
                    if store.start(LevelCatalog.levels[i + 1]) {
                        anchor = nil; message = "A new patch of possibility. Tap a square to begin."
                    }
                }.buttonStyle(GardenButtonStyle()).accessibilityIdentifier("next-level")
            } else if game.level.id.hasPrefix("seed") {
                Button("Another wandering orchard") {
                    if store.start(LevelCatalog.seeded(seed: store.nextSeed)) {
                        anchor = nil; message = "A new patch of possibility."
                    }
                }.buttonStyle(GardenButtonStyle())
            } else {
                Text("All 24 orchards are flourishing. Return for gold harvests or wander into a seeded garden.").font(.subheadline).multilineTextAlignment(.center)
            }
            Button("Grow this one again") { retry() }.font(.headline).frame(minHeight: 44).accessibilityIdentifier("replay")
            Button("Back to my garden", action: onHome).font(.subheadline).frame(minHeight: 44)
        }.gardenCard().accessibilityElement(children: .contain).accessibilityIdentifier("victory")
    }
    private func plant() {
        guard let anchor else { return }
        let result = store.game?.place(at: anchor) ?? .noPlotsRemaining
        if result == .placed {
            self.anchor = nil; store.feedback(); store.persist()
            message = game.canHarvest ? "Your orchard is ready. Harvest now, or keep growing for more stars." : game.isOutOfMoves ? "Try another arrangement, or ask for a hint." : "Plot planted. Look for sunny, watered connections."
        } else { message = result.message }
    }
    private func retry() {
        store.game?.reset()
        #if DEBUG
        store.rewardedPreview.beginGarden(store.game?.level.id)
        #endif
        anchor = nil; inspectedTree = nil
        message = "Fresh soil. A new possibility."; store.persist()
    }
    private func hint() {
        if case .restartRequired = game.hint { confirmHint = true }
        else { showHint() }
    }
    private func showHint() {
        inspectedTree = nil
        switch game.hint {
        case .placement(let next):
            store.game?.rotation = next.rotation
            anchor = next.anchor
            focusBoardRequest &+= 1
            message = "Try row \(next.anchor.row + 1), column \(next.anchor.column + 1), facing \(next.rotation.title.lowercased()). Tap Plant to grow it."
            store.persist()
        case .restartRequired:
            confirmHint = true
        case .readyToHarvest:
            message = "The known path is planted. Your harvest is ready."
        case .unavailable:
            message = "A guide is not available for this planting. You can undo a plot or try a fresh orchard."
        }
    }
}
