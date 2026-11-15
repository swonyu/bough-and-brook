import Foundation

public enum LevelCatalog {
    public static var levels: [Level] { campaign }
    public static let chapterTitles = ["First Light", "Water Ways", "In Bloom", "The Great Harvest"]
    public static let chapterSubtitles = ["Give each little tree a sunny home.", "Let water travel through your trees.", "Leave room for flowers and fruit.", "Bring every part of the orchard together."]
    private static let ts = Plot(.tree, .sun)
    private static let tw = Plot(.tree, .water)
    private static let tt = Plot(.tree, .tree)
    private static let tf = Plot(.tree, .flower)

    // Each authored level includes a verified complete planting, also used by the
    // optional guide. Goals allow more than one arrangement; gold is a challenge,
    // never a claim that this witness is the unique or optimal arrangement.
    public static let campaign: [Level] = [
        make(1, "A Little Light", "Plant the tree beside the pond. Its sun stays next to it.", [FixedCell(2,2,.water)], [ts], [Placement(2,3,.north)], 2),
        make(2, "Two Banks", "Rotate your plots to grow on both sides of the pond.", [FixedCell(2,2,.water),FixedCell(1,2,.rock),FixedCell(3,2,.rock)], [ts,ts], [Placement(2,1,.north),Placement(2,3,.south)], 4),
        make(3, "Root Neighbors", "Water passes from tree to tree. Both still need sunlight.", [FixedCell(2,2,.water),FixedCell(2,0,.sun),FixedCell(1,2,.sun)], [tt], [Placement(2,1,.north)], 5),
        make(4, "Along the Bank", "Two fruitful trees touching each other earn a chain bonus.", [FixedCell(2,2,.water),FixedCell(3,2,.rock)], [ts,ts,ts], [Placement(1,2,.north),Placement(1,1,.west),Placement(2,3,.east)], 6),
        make(5, "Borrowed Sunshine", "A sun lights every tree beside it. Share the warm spots.", [FixedCell(3,2,.water),FixedCell(2,0,.sun),FixedCell(0,3,.rock)], [ts,tt], [Placement(2,2,.north),Placement(2,1,.north)], 7),
        make(6, "The Sunny Row", "Join three trees while leaving space for their sunlight.", [FixedCell(3,2,.water),FixedCell(0,0,.rock),FixedCell(0,4,.rock),FixedCell(4,1,.rock)], [ts,ts,ts], [Placement(2,2,.north),Placement(2,1,.north),Placement(2,3,.north)], 7),
        make(7, "Bring a Pond", "A water plot brings its own pond. Place it beside the sunshine.", [FixedCell(2,2,.sun),FixedCell(1,2,.rock)], [tw], [Placement(2,1,.south)], 2),
        make(8, "A Shared Drink", "One pond can water a whole chain of neighboring trees.", [FixedCell(2,2,.sun),FixedCell(3,3,.rock)], [tw,ts], [Placement(2,1,.north),Placement(3,1,.east)], 5),
        make(9, "The Bend", "Turn the growing chain around the stony corner.", [FixedCell(1,1,.sun),FixedCell(3,1,.rock),FixedCell(0,3,.rock)], [tw,ts,ts], [Placement(2,1,.west),Placement(2,2,.north),Placement(3,2,.east)], 7),
        make(10, "Deep Roots", "A double-tree plot carries water further through the orchard.", [FixedCell(1,2,.sun),FixedCell(2,0,.sun),FixedCell(4,0,.rock)], [tw,tt,ts], [Placement(2,2,.east),Placement(2,1,.north),Placement(3,2,.east)], 9),
        make(11, "A Quiet Square", "Connected trees can form a loop. Every fruitful link counts.", [FixedCell(3,3,.sun),FixedCell(0,2,.rock),FixedCell(4,4,.rock)], [tw,ts,ts,ts], [Placement(3,2,.south),Placement(2,2,.east),Placement(2,1,.north),Placement(3,1,.west)], 10),
        make(12, "South Garden", "Make a connected orchard around its small reservoir.", [FixedCell(2,3,.sun),FixedCell(0,0,.rock),FixedCell(4,4,.rock),FixedCell(1,4,.rock)], [tw,ts,ts,ts], [Placement(2,2,.north),Placement(2,1,.north),Placement(3,1,.west),Placement(3,2,.south)], 10),
        make(13, "First Blossom", "A flower beside a fruitful tree adds one fruit.", [FixedCell(1,2,.sun),FixedCell(2,1,.water),FixedCell(3,1,.rock)], [tf], [Placement(2,2,.east)], 3),
        make(14, "Petal Paths", "Flowers reward productive trees, so keep sun and water close.", [FixedCell(2,2,.water),FixedCell(1,1,.sun),FixedCell(1,3,.sun),FixedCell(4,2,.rock)], [tf,tf], [Placement(2,1,.west),Placement(2,3,.east)], 6),
        make(15, "Bee Corner", "Combine shared sunshine, connected roots, and a flower bonus.", [FixedCell(3,2,.water),FixedCell(1,2,.sun),FixedCell(2,0,.sun),FixedCell(0,4,.rock)], [tf,tt], [Placement(2,2,.east),Placement(2,1,.north)], 8),
        make(16, "Clover Court", "A loop can give flowers a productive neighborhood.", [FixedCell(3,2,.water),FixedCell(1,2,.sun),FixedCell(2,0,.sun),FixedCell(4,4,.rock)], [tf,ts,tt], [Placement(2,2,.east),Placement(3,1,.west),Placement(2,1,.north)], 11),
        make(17, "The Flower Walk", "Let the middle tree connect the two ends of the garden.", [FixedCell(2,1,.water),FixedCell(0,1,.sun),FixedCell(0,2,.sun),FixedCell(0,3,.sun),FixedCell(3,3,.rock)], [ts,tf,ts], [Placement(1,1,.west),Placement(1,2,.south),Placement(1,3,.east)], 8),
        make(18, "Four Seasons", "Bring water first, then surround a square with light and flowers.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.sun),FixedCell(0,0,.rock)], [tw,tf,tf,ts], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(3,1,.west)], 12),
        make(19, "Two Orchards", "Two ponds can support separate gardens. Both harvests count.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.sun),FixedCell(0,4,.water),FixedCell(1,4,.rock)], [tw,tf,tf,ts,ts], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(3,1,.west),Placement(0,3,.west)], 14),
        make(20, "A Place to Bloom", "Leave a flower between neighbors to collect more than one bonus.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.sun),FixedCell(0,4,.water),FixedCell(4,0,.rock)], [tw,tf,tf,ts,tf], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(0,3,.west),Placement(1,3,.east)], 13),
        make(21, "Orchard in Full", "Six plots, two ponds, and room for a generous harvest.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.sun),FixedCell(0,4,.water),FixedCell(0,0,.rock)], [tw,tf,tf,ts,ts,tf], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(3,1,.west),Placement(0,3,.west),Placement(1,3,.east)], 18),
        make(22, "Old Orchard", "A pair of trees can turn a small corner into a long chain.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,0,.sun),FixedCell(2,0,.sun),FixedCell(0,4,.water)], [tw,tf,tt,ts,ts,tf], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.north),Placement(3,1,.west),Placement(0,3,.west),Placement(1,3,.east)], 20),
        make(23, "The Keeper's Tree", "Grow around the old tree. It follows the same sun and water rules.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.tree),FixedCell(0,4,.water),FixedCell(4,4,.rock)], [tw,ts,ts,ts,ts,tf], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(3,1,.west),Placement(0,3,.west),Placement(1,3,.east)], 19),
        make(24, "The Great Harvest", "One connected orchard. Share every sunny square and drop of water.", [FixedCell(3,3,.sun),FixedCell(2,3,.sun),FixedCell(1,1,.tree),FixedCell(1,0,.sun),FixedCell(0,4,.water)], [tw,tt,ts,ts,ts,tf], [Placement(3,2,.south),Placement(2,2,.north),Placement(2,1,.west),Placement(3,1,.west),Placement(0,3,.west),Placement(1,3,.east)], 23)
    ]

    public static func level(id: String) -> Level? { campaign.first { $0.id == id } }

    private static func make(_ number: Int, _ title: String, _ subtitle: String, _ fixed: [FixedCell], _ deck: [Plot], _ solution: [Placement], _ target: Int) -> Level {
        let provisional = Level(id: "orchard-\(number)", title: title, chapterIndex: (number-1)/6, subtitle: subtitle, size: 5, fixedCells: fixed, deck: deck, target: 1, silverTarget: 1, goldTarget: 1, solution: solution)
        var game = GameState(level: provisional)
        for step in solution { precondition(game.place(at: step.anchor, rotation: step.rotation) == .placed, "Invalid authored planting \(number)") }
        let gold = game.harvest.score
        precondition(gold >= target, "Unreachable authored goal \(number): \(gold) < \(target)")
        return Level(id: provisional.id, title: title, chapterIndex: provisional.chapterIndex, subtitle: subtitle, size: 5, fixedCells: fixed, deck: deck, target: target, silverTarget: (target + gold + 1)/2, goldTarget: gold, solution: solution)
    }

    /// Stable across process launches and devices. Seeded gardens are built from
    /// an authored motif with rotation/reflection, shuffled plot order, and a
    /// reproducible sprinkling of stones. The witness is transformed with it.
    public static func seeded(seed: UInt64) -> Level {
        var rng = OrchardRandom(seed: seed)
        let base = campaign[8 + Int(rng.next() % 16)]
        let turns = Int(rng.next() % 4)
        let mirror = rng.next() % 2 == 1
        func transform(_ p: Position) -> Position {
            var q = mirror ? Position(p.row, 4-p.column) : p
            for _ in 0..<turns { q = Position(q.column, 4-q.row) }
            return q
        }
        func transformed(_ p: Placement) -> Placement {
            let a = transform(p.anchor), b = transform(p.second)
            let r: Rotation = b.column > a.column ? .east : b.column < a.column ? .west : b.row > a.row ? .south : .north
            return Placement(anchor: a, rotation: r)
        }
        var pairs = zip(base.deck, base.solution).map { ($0.0, transformed($0.1)) }
        for i in stride(from: pairs.count - 1, through: 1, by: -1) { pairs.swapAt(i, Int(rng.next() % UInt64(i + 1))) }
        var fixed = base.fixedCells.map { FixedCell(transform($0.position), $0.kind) }
        var occupied = Set(fixed.map(\.position))
        for p in pairs { occupied.insert(p.1.anchor); occupied.insert(p.1.second) }
        let extraRocks = Int(rng.next() % 3)
        for _ in 0..<extraRocks {
            let empties = (0..<25).map { Position($0/5,$0%5) }.filter { !occupied.contains($0) }
            if let p = empties.isEmpty ? nil : empties[Int(rng.next() % UInt64(empties.count))] { fixed.append(FixedCell(p,.rock)); occupied.insert(p) }
        }
        return Level(id: "seed-\(seed)", title: "Seed \(seed)", chapterIndex: 3, subtitle: "A fresh arrangement from a familiar little orchard. Same seed, same garden.", size: 5, fixedCells: fixed, deck: pairs.map(\.0), target: base.target, silverTarget: base.silverTarget, goldTarget: base.goldTarget, solution: pairs.map(\.1))
    }
}

public struct OrchardRandom: Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}
