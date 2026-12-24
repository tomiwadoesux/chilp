import SwiftUI

/// Xchilp brand: one accent blue on warm paper. Red only while listening.
enum Ink {
    static let ink = Color(red: 25 / 255, green: 56 / 255, blue: 130 / 255)       // #193882
    static let paper = Color(red: 244 / 255, green: 241 / 255, blue: 234 / 255)   // #F4F1EA
    static let soft = Color(red: 107 / 255, green: 103 / 255, blue: 95 / 255)     // #6B675F
    static let rule = Color(red: 221 / 255, green: 216 / 255, blue: 204 / 255)    // #DDD8CC
    static let card = Color(red: 1, green: 254 / 255, blue: 251 / 255)            // #FFFEFB
    static let chevron = Color(red: 154 / 255, green: 149 / 255, blue: 139 / 255) // #9A958B
    static let live = Color(red: 217 / 255, green: 72 / 255, blue: 43 / 255)      // #D9482B
}

/// Geist for the interface, Newsreader for headings and note text.
enum Face {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        switch weight {
        case .semibold, .bold: return .custom("Geist-SemiBold", size: size)
        case .medium: return .custom("Geist-Medium", size: size)
        default: return .custom("Geist-Regular", size: size)
        }
    }
    static func serif(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Newsreader-SemiBold" : "Newsreader-Regular", size: size)
    }
}

extension Date {
    /// "Today", "Yesterday", a weekday within the last week, otherwise "Dec 19".
    var shortWhen: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: self), to: cal.startOfDay(for: .now)).day ?? 99
        let f = DateFormatter()
        f.dateFormat = days < 7 ? "EEEE" : "MMM d"
        return f.string(from: self)
    }
}

/// The Xchilp mark: four round nodes joined by three lines.
struct LogoMark: View {
    var size: CGFloat = 34
    var color: Color = Ink.ink

    var body: some View {
        Canvas { ctx, sz in
            let s = sz.width / 100
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
            var lines = Path()
            lines.move(to: p(49.8, 9.5)); lines.addLine(to: p(49.8, 59.4))
            lines.move(to: p(9.8, 34)); lines.addLine(to: p(90, 85))
            lines.move(to: p(90, 33.8)); lines.addLine(to: p(49.8, 59.4))
            ctx.stroke(lines, with: .color(color), style: StrokeStyle(lineWidth: 5.2 * s, lineCap: .round))
            for (x, y, r) in [(49.8, 9.5, 9.0), (9.8, 34.0, 9.0), (90.0, 33.8, 9.0), (90.0, 85.0, 9.4)] {
                let rect = CGRect(x: (x - r) * s, y: (y - r) * s, width: 2 * r * s, height: 2 * r * s)
                ctx.fill(Path(ellipseIn: rect), with: .color(color))
            }
        }
        .frame(width: size, height: size * 0.96)
        .accessibilityLabel("Xchilp logo")
    }
}

/// Small grey section heading with an outline icon close to the text.
struct SectionHeading: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 12, weight: .regular))
            Text(text).font(Face.ui(13))
        }
        .foregroundStyle(Ink.soft)
    }
}

/// Frosted surface used for cards and chips.
struct Frost: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Color.white.opacity(0.7), lineWidth: 1))
    }
}

extension View {
    func frost(_ radius: CGFloat) -> some View { modifier(Frost(radius: radius)) }
}

/// Round 36pt chip button used in the top corners.
struct ChipIcon: View {
    let systemName: String
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Ink.ink)
            .frame(width: 36, height: 36)
            .frost(18)
    }
}

struct ChipText: View {
    let text: String
    var leading: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let leading { Image(systemName: leading).font(.system(size: 13, weight: .semibold)) }
            Text(text).font(Face.ui(15, .semibold))
        }
        .foregroundStyle(Ink.ink)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .frost(18)
    }
}

/// The drawn folder: accent back, up to three note cards, frosted front with the count.
struct FolderGlyph: View {
    let cards: [(title: String, snippet: String)]
    let count: Int
    var size: CGFloat = 96
    var open = false

    var body: some View {
        let u = size / 100
        ZStack(alignment: .topLeading) {
            FolderBack().fill(Ink.ink).frame(width: size, height: size)
            ForEach(Array(cards.prefix(3).enumerated()), id: \.offset) { i, c in
                let x: [CGFloat] = [12, 33.5, 55]
                let y: [CGFloat] = [19, 11, 18]
                let rot: [Double] = [-9, 1.5, 10]
                let lift: [CGFloat] = [5, 7.5, 5]
                VStack(alignment: .leading, spacing: 2 * u) {
                    Text(c.title).font(Face.ui(4.6 * u, .semibold)).foregroundStyle(Ink.ink).lineLimit(1)
                    Text(c.snippet).font(Face.ui(4 * u)).foregroundStyle(Ink.soft).lineLimit(6)
                }
                .padding(.horizontal, 3.4 * u).padding(.top, 3.6 * u)
                .frame(width: 33 * u, height: 46 * u, alignment: .topLeading)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 3.4 * u))
                .shadow(color: .black.opacity(0.3), radius: 2 * u, y: 1 * u)
                .rotationEffect(.degrees(rot[i]), anchor: .bottom)
                .offset(x: x[i] * u, y: (y[i] - (open ? lift[i] : 0)) * u)
            }
            RoundedRectangle(cornerRadius: 10.5 * u, style: .continuous)
                .fill(LinearGradient(stops: [
                    .init(color: Color.white.opacity(0.80), location: 0),
                    .init(color: Color.white.opacity(0.42), location: 0.46),
                    .init(color: Color.white.opacity(0.20), location: 1),
                ], startPoint: .top, endPoint: .bottom))
                .overlay {
                    // Fine dot pattern, stronger toward the bottom of the folder front.
                    Canvas { ctx, sz in
                        var y: CGFloat = 1
                        while y < sz.height {
                            let t = (y / sz.height - 0.48) / 0.52
                            if t > 0 {
                                var x: CGFloat = 1
                                while x < sz.width {
                                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.55, y: y - 0.55, width: 1.1, height: 1.1)), with: .color(.white.opacity(0.6 * t)))
                                    x += 4
                                }
                            }
                            y += 4
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10.5 * u, style: .continuous))
                    .allowsHitTesting(false)
                }
                .overlay(RoundedRectangle(cornerRadius: 10.5 * u, style: .continuous).stroke(Color.white.opacity(0.6), lineWidth: 1))
                .overlay(alignment: .bottomTrailing) {
                    Text("\(count)")
                        .font(Face.ui(12, .semibold)).monospacedDigit()
                        .foregroundStyle(Ink.ink)
                        .padding(.horizontal, 7).frame(minWidth: 22, minHeight: 22)
                        .background(Ink.paper, in: Capsule())
                        .padding(6 * u)
                }
                .frame(width: 94 * u, height: 50 * u)
                .rotation3DEffect(.degrees(open ? -34 : -18), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
                .offset(x: 3 * u, y: 44 * u)
        }
        .frame(width: size, height: size)
        .animation(.spring(duration: 0.35), value: open)
    }
}

struct FolderBack: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 100
        var p = Path()
        p.move(to: CGPoint(x: 3 * s, y: 30 * s))
        p.addQuadCurve(to: CGPoint(x: 12 * s, y: 21 * s), control: CGPoint(x: 3 * s, y: 21 * s))
        p.addLine(to: CGPoint(x: 31 * s, y: 21 * s))
        p.addQuadCurve(to: CGPoint(x: 39.4 * s, y: 24.9 * s), control: CGPoint(x: 36 * s, y: 21 * s))
        p.addLine(to: CGPoint(x: 42 * s, y: 28 * s))
        p.addQuadCurve(to: CGPoint(x: 50.4 * s, y: 31.9 * s), control: CGPoint(x: 45 * s, y: 31.9 * s))
        p.addLine(to: CGPoint(x: 88 * s, y: 31.9 * s))
        p.addQuadCurve(to: CGPoint(x: 97 * s, y: 40.9 * s), control: CGPoint(x: 97 * s, y: 31.9 * s))
        p.addLine(to: CGPoint(x: 97 * s, y: 86 * s))
        p.addQuadCurve(to: CGPoint(x: 88 * s, y: 95 * s), control: CGPoint(x: 97 * s, y: 95 * s))
        p.addLine(to: CGPoint(x: 12 * s, y: 95 * s))
        p.addQuadCurve(to: CGPoint(x: 3 * s, y: 86 * s), control: CGPoint(x: 3 * s, y: 95 * s))
        p.closeSubpath()
        return p
    }
}

/// Soft fade so content that scrolls under the bottom bar dissolves into the paper.
struct BottomFade: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: Ink.paper.opacity(0), location: 0),
            .init(color: Ink.paper.opacity(0.25), location: 0.25),
            .init(color: Ink.paper.opacity(0.6), location: 0.4),
            .init(color: Ink.paper, location: 0.55),
        ], startPoint: .top, endPoint: .bottom)
        .allowsHitTesting(false)
    }
}

// MARK: interaction

/// Every tappable thing answers the finger at once: a small, fast, interruptible scale.
struct Press: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.spring(duration: 0.22, bounce: 0.25), value: configuration.isPressed)
    }
}

/// Rows do not shrink; they tint under the finger, like a system list.
struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Ink.ink.opacity(configuration.isPressed ? 0.07 : 0))
            .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.3), value: configuration.isPressed)
    }
}

/// The house spring: quick, a touch of bounce, never linear.
extension Animation {
    static let house = Animation.spring(duration: 0.38, bounce: 0.18)
}

/// Content that rises into place the first time a screen appears, one piece after another.
struct RiseIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let order: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || calm ? 0 : 10)
            .onAppear {
                withAnimation(.spring(duration: 0.5, bounce: 0.1).delay(Double(order) * 0.05)) { shown = true }
            }
    }
}

extension View {
    func riseIn(_ order: Int) -> some View { modifier(RiseIn(order: order)) }
}
