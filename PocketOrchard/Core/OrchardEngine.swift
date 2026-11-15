import Foundation

public struct Position: Codable, Hashable, Sendable {
    public var row: Int
    public var column: Int
    public init(_ row: Int, _ column: Int) { self.row = row; self.column = column }
    public func offset(_ dr: Int, _ dc: Int) -> Position { Position(row + dr, column + dc) }
    public var neighbors: [Position] { [offset(-1, 0), offset(0, 1), offset(1, 0), offset(0, -1)] }
}

public enum CellKind: String, Codable, CaseIterable, Sendable {
    case tree, sun, water, flower, rock
    public var title: String { rawValue.capitalized }
    public var symbol: String {
        switch self { case .tree: "tree.fill"; case .sun: "sun.max.fill"; case .water: "drop.fill"; case .flower: "leaf.fill"; case .rock: "mountain.2.fill" }
    }
}

public enum Rotation: Int, Codable, CaseIterable, Sendable {
    case east, south, west, north
    public var offset: (Int, Int) {
        switch self { case .east: (0, 1); case .south: (1, 0); case .west: (0, -1); case .north: (-1, 0) }
    }
    public var next: Rotation { Rotation(rawValue: (rawValue + 1) % 4)! }
    public var title: String { ["Right", "Down", "Left", "Up"][rawValue] }
}

public struct Plot: Codable, Equatable, Hashable, Sendable {
    public let first: CellKind
    public let second: CellKind
    public init(_ first: CellKind, _ second: CellKind) { self.first = first; self.second = second }
    public var title: String { "\(first.title) + \(second.title)" }
}

public struct FixedCell: Codable, Equatable, Sendable {
    public let position: Position
    public let kind: CellKind
    public init(_ row: Int, _ column: Int, _ kind: CellKind) { position = Position(row, column); self.kind = kind }
    public init(_ position: Position, _ kind: CellKind) { self.position = position; self.kind = kind }
}

public struct Placement: Codable, Equatable, Sendable {
    public let anchor: Position
    public let rotation: Rotation
    public init(_ row: Int, _ column: Int, _ rotation: Rotation) { anchor = Position(row, column); self.rotation = rotation }
    public init(anchor: Position, rotation: Rotation) { self.anchor = anchor; self.rotation = rotation }
    public var second: Position { let d = rotation.offset; return anchor.offset(d.0, d.1) }
}

public struct Level: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let chapterIndex: Int
    public let subtitle: String
    public let size: Int
    public let fixedCells: [FixedCell]
    public let deck: [Plot]
    public let target: Int
    public let silverTarget: Int
    public let goldTarget: Int
    public let solution: [Placement]
    public var targetScore: Int { target }
    public var moveBudget: Int { deck.count }
    public var chapterTitle: String { LevelCatalog.chapterTitles[min(max(chapterIndex, 0), 3)] }
    public func stars(for score: Int) -> Int { score >= goldTarget ? 3 : score >= silverTarget ? 2 : score >= target ? 1 : 0 }
    public func contains(_ p: Position) -> Bool { p.row >= 0 && p.column >= 0 && p.row < size && p.column < size }
    public var isValid: Bool {
        size >= 3 && size <= 8 && !deck.isEmpty &&
        fixedCells.count <= size * size && deck.count <= (size * size - fixedCells.count) / 2 &&
        target > 0 && silverTarget >= target && goldTarget >= silverTarget &&
        fixedCells.allSatisfy { contains($0.position) } && Set(fixedCells.map(\.position)).count == fixedCells.count &&
        deck.allSatisfy { $0.first != .rock && $0.second != .rock }
    }

    /// Structural validity intentionally permits engine fixtures without a guide.
    /// A playable guide additionally needs a complete, legal gold witness.
    public var hasValidSolution: Bool {
        guard isValid, solution.count == deck.count else { return false }
        var witness = GameState(level: self)
        for step in solution {
            guard witness.place(at: step.anchor, rotation: step.rotation) == .placed else { return false }
        }
        return witness.harvest.score >= goldTarget
    }

    /// A conservative bound, not an optimal-score claim. Better-than-guide
    /// harvests remain valid; impossible integers cannot unlock saved progress.
    public var scoreUpperBound: Int {
        guard isValid else { return 0 }
        let trees = fixedCells.filter { $0.kind == .tree }.count +
            deck.reduce(0) { $0 + ($1.first == .tree ? 1 : 0) + ($1.second == .tree ? 1 : 0) }
        let flowers = fixedCells.filter { $0.kind == .flower }.count +
            deck.reduce(0) { $0 + ($1.first == .flower ? 1 : 0) + ($1.second == .flower ? 1 : 0) }
        let links = min(trees * max(0, trees - 1) / 2, 2 * size * (size - 1))
        return 2 * trees + min(4 * trees, 4 * flowers) + links
    }
}

public struct TreeStatus: Equatable, Sendable {
    public let sunlit: Bool
    public let watered: Bool
    public let flowers: Int
    public var productive: Bool { sunlit && watered }
}

public struct HarvestReport: Equatable, Sendable {
    public let fruit: Int
    public let flowerBonus: Int
    public let chainBonus: Int
    public let trees: [Position: TreeStatus]
    public var score: Int { fruit + flowerBonus + chainBonus }
    public var productiveTrees: Int { trees.values.filter(\.productive).count }
    public var totalTrees: Int { trees.count }
}

public enum PlacementResult: String, Sendable {
    case placed, outOfBounds, occupied, noPlotsRemaining, alreadyHarvested
    public var message: String {
        switch self {
        case .placed: "Plot planted."
        case .outOfBounds: "Both halves need to fit inside the orchard."
        case .occupied: "Choose two empty neighboring squares."
        case .noPlotsRemaining: "The basket is empty. Undo a plot or try again."
        case .alreadyHarvested: "This orchard has already been harvested."
        }
    }
}

public enum GardenHint: Equatable, Sendable {
    case placement(Placement)
    case restartRequired
    case readyToHarvest
    case unavailable
}

public struct GameState: Codable, Equatable, Sendable {
    public let level: Level
    public private(set) var placements: [Placement] = []
    public var rotation: Rotation = .east
    public private(set) var finished = false
    public init(level: Level) { self.level = level }
    public var moveCount: Int { placements.count }
    public var remainingMoves: Int { max(0, level.deck.count - moveCount) }
    public var currentPlot: Plot? { moveCount < level.deck.count ? level.deck[moveCount] : nil }
    public var canHarvest: Bool { !finished && harvest.score >= level.target }
    public var isWon: Bool { finished && harvest.score >= level.target }
    public var isOutOfMoves: Bool { remainingMoves == 0 && !canHarvest && !finished }
    public var hint: GardenHint {
        guard !finished, level.hasValidSolution else { return .unavailable }
        guard Array(level.solution.prefix(moveCount)) == placements else { return .restartRequired }
        guard moveCount < level.solution.count else { return canHarvest ? .readyToHarvest : .unavailable }
        let next = level.solution[moveCount]
        guard canPlace(at: next.anchor, rotation: next.rotation) == .placed else { return .unavailable }
        return .placement(next)
    }
    public var board: [CellKind?] {
        var result = Array<CellKind?>(repeating: nil, count: level.size * level.size)
        for cell in level.fixedCells where level.contains(cell.position) { result[cell.position.row * level.size + cell.position.column] = cell.kind }
        for (i, p) in placements.enumerated() where i < level.deck.count && level.contains(p.anchor) && level.contains(p.second) {
            result[p.anchor.row * level.size + p.anchor.column] = level.deck[i].first
            result[p.second.row * level.size + p.second.column] = level.deck[i].second
        }
        return result
    }
    public func cell(at p: Position) -> CellKind? { level.contains(p) ? board[p.row * level.size + p.column] : nil }
    public func canPlace(at p: Position, rotation: Rotation? = nil) -> PlacementResult {
        if finished { return .alreadyHarvested }
        if currentPlot == nil { return .noPlotsRemaining }
        let placement = Placement(anchor: p, rotation: rotation ?? self.rotation)
        guard level.contains(p), level.contains(placement.second) else { return .outOfBounds }
        guard cell(at: p) == nil, cell(at: placement.second) == nil else { return .occupied }
        return .placed
    }
    @discardableResult public mutating func place(at p: Position, rotation: Rotation? = nil) -> PlacementResult {
        let selected = rotation ?? self.rotation
        let result = canPlace(at: p, rotation: selected)
        if result == .placed { placements.append(Placement(anchor: p, rotation: selected)) }
        return result
    }
    @discardableResult public mutating func undo() -> Bool {
        guard !finished, !placements.isEmpty else { return false }
        placements.removeLast(); return true
    }
    public mutating func reset() { placements.removeAll(); rotation = .east; finished = false }
    @discardableResult public mutating func finish() -> Bool {
        guard canHarvest else { return false }; finished = true; return true
    }
    public var harvest: HarvestReport {
        let cells = board
        func kind(_ p: Position) -> CellKind? { level.contains(p) ? cells[p.row * level.size + p.column] : nil }
        let treePositions = (0..<level.size * level.size).compactMap { cells[$0] == .tree ? Position($0 / level.size, $0 % level.size) : nil }
        var watered = Set<Position>()
        var queue = treePositions.filter { p in p.neighbors.contains { kind($0) == .water } }
        watered.formUnion(queue)
        var head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            for n in p.neighbors where kind(n) == .tree && !watered.contains(n) { watered.insert(n); queue.append(n) }
        }
        var statuses: [Position: TreeStatus] = [:]
        for p in treePositions {
            statuses[p] = TreeStatus(sunlit: p.neighbors.contains { kind($0) == .sun }, watered: watered.contains(p), flowers: p.neighbors.filter { kind($0) == .flower }.count)
        }
        let productive = Set(statuses.filter { $0.value.productive }.map(\.key))
        let links = productive.reduce(0) { total, p in total + [p.offset(0, 1), p.offset(1, 0)].filter { productive.contains($0) }.count }
        return HarvestReport(fruit: productive.count * 2, flowerBonus: productive.reduce(0) { $0 + (statuses[$1]?.flowers ?? 0) }, chainBonus: links, trees: statuses)
    }
    public var isValid: Bool {
        guard level.isValid, placements.count <= level.deck.count else { return false }
        var replay = GameState(level: level)
        for p in placements { guard replay.place(at: p.anchor, rotation: p.rotation) == .placed else { return false } }
        return !finished || replay.harvest.score >= level.target
    }
    private enum CodingKeys: String, CodingKey { case level, placements, rotation, finished }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decode(Level.self, forKey: .level)
        placements = try c.decode([Placement].self, forKey: .placements)
        rotation = try c.decode(Rotation.self, forKey: .rotation)
        finished = try c.decode(Bool.self, forKey: .finished)
        guard isValid else { throw DecodingError.dataCorruptedError(forKey: .placements, in: c, debugDescription: "The saved orchard contains invalid placements.") }
    }
}
