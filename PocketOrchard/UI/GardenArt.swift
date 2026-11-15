import SwiftUI

enum Garden {
    static let cream = Color(red: 0.97, green: 0.95, blue: 0.88)
    static let paper = Color(red: 1, green: 0.99, blue: 0.95)
    static let ink = Color(red: 0.13, green: 0.26, blue: 0.20)
    static let muted = Color(red: 0.35, green: 0.42, blue: 0.32)
    static let green = Color(red: 0.24, green: 0.43, blue: 0.30)
    static let leaf = Color(red: 0.47, green: 0.64, blue: 0.32)
    static let coral = Color(red: 0.83, green: 0.30, blue: 0.22)
    static let gold = Color(red: 0.91, green: 0.65, blue: 0.22)
    static let medal = Color(red: 0.62, green: 0.41, blue: 0.10)
    static let water = Color(red: 0.25, green: 0.53, blue: 0.63)
}

struct OrchardGlyph: View {
    let kind: CellKind
    var ripe = false
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                switch kind {
                case .tree: tree(s)
                case .sun: sun(s)
                case .water: water(s)
                case .flower: flower(s)
                case .rock: rock(s)
                }
            }.frame(width: geo.size.width, height: geo.size.height)
        }.accessibilityHidden(true)
    }

    // Keep the small tray silhouettes simple; board cells have room for a few crisp details.
    private func tree(_ s: CGFloat) -> some View {
        let bark = Color(red: 0.47, green: 0.31, blue: 0.19)
        let canopyLight = Color(red: 0.58, green: 0.71, blue: 0.38)
        let fruit = ripe ? Garden.coral : Color(red: 0.86, green: 0.80, blue: 0.43)
        return ZStack {
            Ellipse().fill(Garden.ink.opacity(0.10)).frame(width: s * 0.7, height: s * 0.20).offset(y: s * 0.33)
            RoundedRectangle(cornerRadius: s * 0.04).fill(bark).frame(width: s * 0.12, height: s * 0.48).offset(y: s * 0.14)
            if s >= 32 {
                Capsule().fill(Garden.paper.opacity(0.16)).frame(width: s * 0.025, height: s * 0.22).offset(x: -s * 0.025, y: s * 0.25)
            }
            Circle().fill(LinearGradient(colors: [Garden.leaf, Garden.green], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s * 0.66, height: s * 0.66).offset(x: -s * 0.07, y: -s * 0.08)
            Circle().fill(LinearGradient(colors: [canopyLight, Garden.leaf], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s * 0.60, height: s * 0.60).offset(x: s * 0.09, y: -s * 0.16)
            Circle().fill(canopyLight).frame(width: s * 0.34, height: s * 0.34).offset(x: -s * 0.09, y: -s * 0.24)
            if s >= 32 {
                Circle().trim(from: 0.55, to: 0.80)
                    .stroke(Garden.paper.opacity(0.24), style: StrokeStyle(lineWidth: s * 0.025, lineCap: .round))
                    .frame(width: s * 0.25, height: s * 0.25).offset(x: -s * 0.09, y: -s * 0.24)
            }
            ForEach(0..<3) { i in
                ZStack {
                    Circle().fill(fruit)
                    if s >= 32 {
                        Capsule().fill(Garden.ink.opacity(0.50)).frame(width: s * 0.018, height: s * 0.055)
                            .rotationEffect(.degrees(-12)).offset(y: -s * 0.085)
                        Circle().fill(Garden.paper.opacity(0.45)).frame(width: s * 0.045, height: s * 0.045)
                            .offset(x: -s * 0.03, y: -s * 0.03)
                    }
                }.frame(width: s * 0.15, height: s * 0.15)
                    .offset(x: s * [-0.20, 0.19, 0.0][i], y: s * [-0.08, -0.16, 0.08][i])
            }
        }
    }

    private func sun(_ s: CGFloat) -> some View {
        ZStack {
            ForEach(0..<8) { i in
                Capsule().fill(Garden.gold).frame(width: s * 0.065, height: s * 0.15)
                    .offset(y: -s * 0.36).rotationEffect(.degrees(Double(i) * 45))
            }
            Circle().fill(LinearGradient(colors: [Garden.gold.opacity(0.84), Garden.gold], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s * 0.47, height: s * 0.47)
            if s >= 32 {
                Circle().trim(from: 0.54, to: 0.76)
                    .stroke(Garden.paper.opacity(0.55), style: StrokeStyle(lineWidth: s * 0.04, lineCap: .round))
                    .frame(width: s * 0.32, height: s * 0.32).offset(x: -s * 0.01, y: -s * 0.01)
            }
        }
    }

    private func water(_ s: CGFloat) -> some View {
        ZStack {
            OrchardPond().fill(LinearGradient(colors: [Garden.water.opacity(0.18), Garden.water.opacity(0.34)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s * 0.88, height: s * 0.70)
            OrchardPond().stroke(Garden.water.opacity(0.16), lineWidth: s * 0.02)
                .frame(width: s * 0.88, height: s * 0.70)
            if s >= 32 {
                Wave().stroke(Garden.paper.opacity(0.65), style: StrokeStyle(lineWidth: s * 0.025, lineCap: .round))
                    .frame(width: s * 0.25, height: s * 0.04).offset(x: -s * 0.18, y: -s * 0.25)
            }
            ForEach(0..<3) { i in
                Wave().stroke(Garden.water, style: StrokeStyle(lineWidth: s * 0.045, lineCap: .round))
                    .frame(width: s * 0.60, height: s * 0.10).offset(y: s * (Double(i) * 0.17 - 0.17))
            }
        }
    }

    private func flower(_ s: CGFloat) -> some View {
        let petal = Color(red: 0.88, green: 0.57, blue: 0.48)
        return ZStack {
            Capsule().fill(Garden.green).frame(width: s * 0.06, height: s * 0.55).offset(y: s * 0.15)
            Ellipse().fill(Garden.leaf).frame(width: s * 0.26, height: s * 0.12)
                .rotationEffect(.degrees(-30)).offset(x: s * 0.11, y: s * 0.22)
            if s >= 32 {
                Ellipse().fill(Garden.green).frame(width: s * 0.20, height: s * 0.10)
                    .rotationEffect(.degrees(30)).offset(x: -s * 0.08, y: s * 0.31)
            }
            ForEach(0..<5) { i in
                Ellipse().fill(LinearGradient(colors: [petal.opacity(0.80), petal], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: s * 0.22, height: s * 0.32).offset(y: -s * 0.20)
                    .rotationEffect(.degrees(Double(i) * 72)).offset(y: -s * 0.10)
            }
            Circle().fill(Garden.gold).frame(width: s * 0.20, height: s * 0.20).offset(y: -s * 0.10)
            if s >= 32 {
                Circle().fill(Garden.paper.opacity(0.45)).frame(width: s * 0.055, height: s * 0.055)
                    .offset(x: -s * 0.03, y: -s * 0.13)
            }
        }
    }

    private func rock(_ s: CGFloat) -> some View {
        let stone = Color(red: 0.65, green: 0.66, blue: 0.54)
        return ZStack {
            Ellipse().fill(Garden.ink.opacity(0.08)).frame(width: s * 0.72, height: s * 0.13).offset(y: s * 0.34)
            ZStack {
                OrchardStone().fill(LinearGradient(colors: [stone.opacity(0.88), stone], startPoint: .topLeading, endPoint: .bottomTrailing))
                if s >= 32 { OrchardStoneFacet().fill(Garden.paper.opacity(0.20)) }
            }.frame(width: s * 0.75, height: s * 0.52).rotationEffect(.degrees(-12)).offset(y: s * 0.10)
        }
    }
}

private struct OrchardPond: Shape {
    func path(in r: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var p = Path()
        p.move(to: point(0.20, 0.08))
        p.addCurve(to: point(0.77, 0.09), control1: point(0.38, 0.01), control2: point(0.57, 0.00))
        p.addCurve(to: point(0.98, 0.47), control1: point(0.94, 0.12), control2: point(0.99, 0.29))
        p.addCurve(to: point(0.83, 0.88), control1: point(0.97, 0.68), control2: point(0.96, 0.84))
        p.addCurve(to: point(0.28, 0.97), control1: point(0.66, 0.97), control2: point(0.45, 1.00))
        p.addCurve(to: point(0.03, 0.68), control1: point(0.10, 0.95), control2: point(0.01, 0.85))
        p.addCurve(to: point(0.20, 0.08), control1: point(0.00, 0.39), control2: point(0.04, 0.15))
        p.closeSubpath()
        return p
    }
}

private struct OrchardStone: Shape {
    func path(in r: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var p = Path()
        p.move(to: point(0.16, 0.10))
        p.addQuadCurve(to: point(0.72, 0.04), control: point(0.42, 0.02))
        p.addQuadCurve(to: point(0.94, 0.30), control: point(0.90, 0.06))
        p.addQuadCurve(to: point(0.96, 0.76), control: point(1.00, 0.54))
        p.addQuadCurve(to: point(0.70, 0.96), control: point(0.95, 0.94))
        p.addQuadCurve(to: point(0.20, 0.94), control: point(0.43, 1.00))
        p.addQuadCurve(to: point(0.04, 0.68), control: point(0.06, 0.94))
        p.addQuadCurve(to: point(0.16, 0.10), control: point(0.00, 0.30))
        p.closeSubpath()
        return p
    }
}

private struct OrchardStoneFacet: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.16, y: r.minY + r.height * 0.18))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.48, y: r.minY + r.height * 0.09))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.75, y: r.minY + r.height * 0.16))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.53, y: r.minY + r.height * 0.36))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.12, y: r.minY + r.height * 0.43))
        p.closeSubpath()
        return p
    }
}

struct Wave: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: 0, y: r.midY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.midY), control1: CGPoint(x: r.width * 0.3, y: -r.height), control2: CGPoint(x: r.width * 0.65, y: r.height * 2))
        return p
    }
}

struct OrchardLandscape: View {
    var compact = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                Circle().fill(Garden.gold.opacity(0.6)).frame(width: 70, height: 70).offset(x: g.size.width * 0.29, y: -40)
                Ellipse().fill(Color(red: 0.83, green: 0.87, blue: 0.65)).frame(width: g.size.width * 1.25, height: 160).offset(x: -30, y: 88)
                Ellipse().fill(Color(red: 0.68, green: 0.77, blue: 0.54)).frame(width: g.size.width * 1.3, height: 150).offset(x: 65, y: 116)
                Wave().stroke(Garden.water.opacity(0.75), style: StrokeStyle(lineWidth: 20, lineCap: .round)).frame(width: g.size.width * 0.9, height: 40).rotationEffect(.degrees(-18)).offset(x: 100, y: 90)
                ForEach(0..<5) { i in
                    OrchardGlyph(kind: .tree, ripe: true).frame(width: [78.0, 95, 78, 65, 65][i], height: [90.0, 108, 90, 75, 75][i])
                        .offset(x: g.size.width * [-0.32, -0.06, 0.22, -0.22, 0.12][i], y: [26.0, 5, 39, 85, 92][i])
                }
                OrchardGlyph(kind: .flower).frame(width: 28, height: 28).offset(x: -g.size.width * 0.4, y: 95)
                OrchardGlyph(kind: .flower).frame(width: 22, height: 22).offset(x: g.size.width * 0.4, y: 94)
            }.frame(width: g.size.width, height: g.size.height)
        }.frame(height: compact ? 150 : 225).clipped().accessibilityHidden(true)
    }
}

struct GardenButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var filled = true
    var compact = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .semibold))
            .padding(.horizontal, compact ? 12 : 20).padding(.vertical, compact ? 8 : 15)
            .frame(maxWidth: .infinity, minHeight: compact ? 44 : 50)
            .foregroundStyle(isEnabled ? (filled ? Garden.paper : Garden.ink) : Garden.muted)
            .background(isEnabled ? (filled ? Garden.ink : Garden.paper) : Garden.cream, in: RoundedRectangle(cornerRadius: compact ? 14 : 18))
            .overlay(RoundedRectangle(cornerRadius: compact ? 14 : 18).stroke(Garden.ink.opacity(isEnabled && filled ? 0 : 0.14), lineWidth: 1))
            .opacity(isEnabled && configuration.isPressed ? 0.75 : 1)
    }
}

struct GardenActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Garden.ink : Garden.muted)
            .background(isEnabled && configuration.isPressed ? Garden.cream : Color.clear, in: RoundedRectangle(cornerRadius: 10))
    }
}

extension View {
    func gardenCard() -> some View {
        self.padding(18).background(Garden.paper, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Garden.ink.opacity(0.07), lineWidth: 1))
    }
}
