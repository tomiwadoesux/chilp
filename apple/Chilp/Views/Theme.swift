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
    /// Cool black for what is read: titles, names, note text. Blue stays for what is touched or looked at.
    static let text = Color(red: 22 / 255, green: 24 / 255, blue: 29 / 255)       // #16181D
    static let note = Color(red: 43 / 255, green: 42 / 255, blue: 38 / 255)       // #2B2A26
    static let cardRule = Color(red: 232 / 255, green: 227 / 255, blue: 216 / 255) // #E8E3D8
    static let line = Color(red: 228 / 255, green: 223 / 255, blue: 212 / 255)     // #E4DFD4
    static let page = Color(red: 74 / 255, green: 71 / 255, blue: 63 / 255)        // #4A473F
    static let sheet = Color(red: 251 / 255, green: 250 / 255, blue: 246 / 255)   // #FBFAF6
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
    /// Poems are set in Newsreader italic.
    static func italic(_ size: CGFloat) -> Font { .custom("Newsreader-Italic", size: size) }
}

extension Date {
    /// "Today", "Yesterday", a weekday within the last week, otherwise "Dec 19".
    var shortWhen: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: self), to: cal.startOfDay(for: .now)).day ?? 99
        let f = DateFormatter()
        f.dateFormat = days <= 4 ? "EEEE" : "MMM d"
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
/// A stack: a page with a thick band across it. With a plus it means New stack. Drawn on a 24 point grid.
struct StackIcon: View {
    let size: CGFloat
    let line: CGFloat
    var plus = false

    var body: some View {
        let u = size / 24
        let x: CGFloat = plus ? 4 : 6, w: CGFloat = plus ? 11 : 12
        ZStack {
            RoundedRectangle(cornerRadius: 1.5 * u).path(in: CGRect(x: x * u, y: 3.5 * u, width: w * u, height: 17 * u))
                .stroke(style: StrokeStyle(lineWidth: line * u, lineCap: .round, lineJoin: .round))
            Path { p in
                p.move(to: CGPoint(x: (plus ? 2 : 3.5) * u, y: 13.5 * u)); p.addLine(to: CGPoint(x: (plus ? 17 : 20.5) * u, y: 13.5 * u))
            }
            .stroke(style: StrokeStyle(lineWidth: (plus ? 3.2 : 3.6) * u, lineCap: .round))
            if plus {
                Path { p in
                    p.move(to: CGPoint(x: 20 * u, y: 3.5 * u)); p.addLine(to: CGPoint(x: 20 * u, y: 9.5 * u))
                    p.move(to: CGPoint(x: 17 * u, y: 6.5 * u)); p.addLine(to: CGPoint(x: 23 * u, y: 6.5 * u))
                }
                .stroke(style: StrokeStyle(lineWidth: line * u, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SectionHeading: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 4) {
            if icon == "stack" { StackIcon(size: 14, line: 2) } else { Image(systemName: icon).font(.system(size: 12, weight: .regular)) }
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

/// Round 36pt Liquid Glass button used in the top corners.
struct ChipIcon: View {
    let systemName: String
    var body: some View {
        Group {
            if systemName == "stack.plus" { StackIcon(size: 18, line: 1.8, plus: true) } else { Image(systemName: systemName).font(.system(size: 15, weight: .semibold)) }
        }
            .foregroundStyle(Ink.ink)
            .frame(width: 36, height: 36)
            .glassEffect(.regular, in: .circle)
            .contentShape(Rectangle().inset(by: -4))   // a 36pt circle, a 44pt target
    }
}

struct ChipText: View {
    let text: String
    var leading: String? = nil
    var filled = false
    var body: some View {
        HStack(spacing: 5) {
            if let leading { Image(systemName: leading).font(.system(size: 13, weight: .semibold)) }
            Text(text).font(Face.ui(15, .semibold))
        }
        .foregroundStyle(filled ? Ink.paper : Ink.ink)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .glassEffect(filled ? .regular.tint(Ink.ink) : .regular, in: .capsule)
        .contentShape(Rectangle().inset(by: -4))
    }
}

/// What is written on a stack's front page. The lines step over the band: one that would touch it starts just under it
/// instead, and may take more than one row there. Only whole rows are shown, so nothing is ever cut in half.
struct FrontLines: View {
    let lines: [String]
    let top: CGFloat, bottom: CGFloat
    let band: ClosedRange<CGFloat>
    let gap: CGFloat, size: CGFloat, pitch: CGFloat, width: CGFloat
    let color: Color

    var body: some View {
        let above = max(0, Int(((band.lowerBound - top) / pitch).rounded(.down)))
        let under = max(top, band.upperBound + gap)
        let rows = max(0, Int(((bottom - under) / pitch).rounded(.down)))
        // What the font leaves between its own line height and the drawing's.
        let air = max(0, pitch - (UIFont(name: "Geist-Regular", size: size)?.lineHeight ?? pitch))
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.prefix(above).enumerated()), id: \.offset) { _, l in one(l) }
            }
            .offset(y: top)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.dropFirst(above).prefix(rows).enumerated()), id: \.offset) { i, l in
                    if i == 0 {
                        Text(l).font(.custom("Geist-Regular", fixedSize: size)).foregroundStyle(color)
                            .lineSpacing(air).lineLimit(rows).fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, air / 2)
                            .frame(width: width, alignment: .leading)
                    } else { one(l) }
                }
            }
            .frame(width: width, height: CGFloat(rows) * pitch, alignment: .topLeading)
            .clipped()
            .offset(y: under)
        }
        .frame(width: width, alignment: .topLeading)
    }

    func one(_ l: String) -> some View {
        Text(l).font(.custom("Geist-Regular", fixedSize: size)).foregroundStyle(color).lineLimit(1)
            .frame(width: width, height: pitch, alignment: .leading)
    }
}

/// The same closed stack drawn for a 132pt tile, so three fit across a phone. It is its own drawing, not the large one
/// made smaller, so every dither pixel is still one point. The writing does not grow with the phone's text size.
struct SmallStack: View {
    let title: String
    let lines: [String]
    let count: Int
    /// The band's place on the large drawing: 56, 76, 96, 116 or 128.
    let band: Int
    /// Selected in edit mode: the front page turns blue and the count becomes a tick.
    var selected = false
    private static let tops: [Int: CGFloat] = [56: 36, 76: 53, 96: 69, 116: 86, 128: 96]

    var body: some View {
        let y = Self.tops[band] ?? 69
        ZStack(alignment: .topLeading) {
            Image("small-\(band)").interpolation(.none).resizable().frame(width: 132, height: 132)
            if selected { RoundedRectangle(cornerRadius: 2).fill(Ink.ink).frame(width: 78, height: 103).offset(x: 27, y: 13) }
            Text(title).font(.custom("Newsreader-SemiBold", fixedSize: 10.5)).foregroundStyle(selected ? Ink.paper : Ink.ink).lineLimit(1)
                .frame(width: 68, height: 12, alignment: .leading).offset(x: 32, y: 17)
            FrontLines(lines: lines, top: 32, bottom: 113, band: y...(y + 20), gap: 3, size: 7, pitch: 9.5, width: 68, color: selected ? Ink.paper.opacity(0.78) : Ink.soft)
                .offset(x: 32)
            Rectangle().fill(Ink.paper).frame(width: 92, height: selected ? 24 : 20).offset(x: 20, y: selected ? y - 2 : y)
            Image("small-band").interpolation(.none).resizable().frame(width: 92, height: 20).offset(x: 20, y: y)
            Group {
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Ink.ink)
                        .frame(width: 16, height: 16).background(Ink.paper)
                        .frame(width: 109, alignment: .trailing).offset(y: y + 2)
                } else {
                    Text("\(count)").font(.custom("Geist-SemiBold", fixedSize: 9)).monospacedDigit().foregroundStyle(Ink.ink)
                        .padding(.horizontal, 2).frame(minWidth: 12).frame(height: 12).background(Ink.paper)
                        .frame(width: 107, alignment: .trailing).offset(y: y + 4)
                }
            }
        }
        // The last five points of the drawing hold only a few dots of shadow; the name may come up under them.
        .frame(width: 132, height: 127, alignment: .top)
        .accessibilityHidden(true)
    }
}

/// A folder as a banded stack of pages, in three layers: the blank dithered pages, the newest
/// note's title and lines written on the front page, then the band with the count in a square box.
struct StackView: View {
    let title: String
    let lines: [String]
    var count: Int? = nil
    var band: Int = 96
    var size: CGFloat = 160
    var empty: String? = nil
    /// Selected in edit mode: the writing gives way to a plain light page with a tick.
    var selected = false

    var body: some View {
        let u = size / 160
        let shown = lines.isEmpty ? (empty.map { [$0] } ?? []) : Array(lines.prefix(8))
        ZStack(alignment: .topLeading) {
            Image("stack-pages-\(band)").interpolation(.none).resizable().frame(width: size, height: size)
            Group {
                Text(title).font(.custom("Newsreader-SemiBold", fixedSize: 12 * u)).foregroundStyle(Ink.ink).lineLimit(1)
                    .frame(width: 80 * u, height: 14 * u, alignment: .leading).offset(x: 40 * u, y: 21 * u)
                FrontLines(lines: shown, top: 40 * u, bottom: 135 * u, band: (CGFloat(band - 12) * u)...(CGFloat(band + 14) * u), gap: 4 * u, size: 8 * u, pitch: 11 * u, width: 80 * u, color: Ink.soft)
                    .offset(x: 40 * u)
            }
            .opacity(selected ? 0 : 1)
            if selected {
                Rectangle().fill(Ink.paper).frame(width: 92 * u, height: 124 * u).offset(x: 34 * u, y: 16 * u)
                Image(systemName: "checkmark").font(.system(size: 24 * u, weight: .semibold)).foregroundStyle(Ink.ink)
                    .frame(width: 92 * u, height: 34 * u)
                    .offset(x: 34 * u, y: (band > 90 ? CGFloat(20 + band - 12) / 2 : CGFloat(band + 12 + 144) / 2) * u - 17 * u)
            }
            Rectangle().fill(Ink.paper).frame(width: 112 * u, height: 24 * u).offset(x: 24 * u, y: CGFloat(band - 12) * u)
            Image("stack-band-\(band)").interpolation(.none).resizable().frame(width: size, height: size)
            if let count {
                Text("\(count)").font(.custom("Geist-SemiBold", fixedSize: 8 * u)).monospacedDigit().foregroundStyle(Ink.ink)
                    .padding(.horizontal, 3 * u).frame(minWidth: 12 * u).frame(height: 12 * u)
                    .background(Ink.paper)
                    .frame(width: 130 * u, alignment: .trailing)
                    .offset(y: CGFloat(band - 6) * u)
            }
        }
        .frame(width: size, height: size, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// The stack opening on the folder page: five frames, played once in under half a second.
struct StackSprite: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var frame = 0
    var body: some View {
        Image("stack-open-\(frame)").interpolation(.none).resizable().frame(width: 54, height: 64)
            .accessibilityHidden(true)
            .task {
                if calm { frame = 4; return }
                try? await Task.sleep(for: .milliseconds(220))
                for f in 1...4 {
                    frame = f
                    try? await Task.sleep(for: .milliseconds(112))
                }
            }
    }
}

/// The small dithered square that stands for a note's folder; a tick when the note is selected.
struct Cover: View {
    var on = false
    var body: some View {
        if on {
            Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(Ink.ink)
                .frame(width: 14, height: 14).background(Ink.paper, in: RoundedRectangle(cornerRadius: 4))
        } else {
            Canvas { ctx, _ in
                for y in stride(from: 2.5, to: 14.0, by: 3.0) {
                    for x in stride(from: 2.5, to: 14.0, by: 3.0) {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 0.55, y: y - 0.55, width: 1.1, height: 1.1)), with: .color(Ink.ink))
                    }
                }
            }
            .frame(width: 14, height: 14)
            .background(Ink.paper, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.ink, lineWidth: 1.2))
        }
    }
}

/// A slim progress track: how much of a list is done.
struct Track: View {
    let part: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.ink.opacity(0.16))
                Capsule().fill(Ink.ink).frame(width: g.size.width * part)
            }
        }
        .frame(height: 5)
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
/// Down is near instant; up springs back a little slower, so even a quick tap is seen.
struct Press: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var calm
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !calm ? scale : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.08) : .spring(duration: 0.34, bounce: 0.32), value: configuration.isPressed)
    }
}

/// The screens draw their own top corners, so the system bar is hidden. Without this, hiding it also kills the swipe back from the left edge.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    open override func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}

/// Rows do not shrink; they tint under the finger, like a system list.
struct RowPress: ButtonStyle {
    /// Selected in edit mode.
    var on = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // The tint runs a little past the words, so a line without a box still answers as a whole.
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ink.ink.opacity(on ? 1 : configuration.isPressed ? 0.07 : 0)).padding(.horizontal, -10))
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
