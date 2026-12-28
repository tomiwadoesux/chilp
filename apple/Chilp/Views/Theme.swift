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
    static let hint = Color(red: 139 / 255, green: 134 / 255, blue: 124 / 255)     // #8B867C
    static let field = Color(red: 232 / 255, green: 229 / 255, blue: 221 / 255)    // #E8E5DD
    static let mark = Color(red: 221 / 255, green: 226 / 255, blue: 238 / 255)     // #DDE2EE
    static let box = Color(red: 201 / 255, green: 195 / 255, blue: 181 / 255)      // #C9C3B5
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
            if icon == "stack" { StackIcon(size: 14, line: 2) } else if icon == "shelf" { ShelfIcon(size: 15, line: 2) } else { Image(systemName: icon).font(.system(size: 12, weight: .regular)) }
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

/// Liquid Glass for the buttons along the top. The glass brings a wide soft shadow of its own; it is cut away at the
/// button's edge, and a hairline and a trace of shadow take its place.
struct TopGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    var filled = false
    func body(content: Content) -> some View {
        content
            .glassEffect(filled ? .regular.tint(Ink.ink) : .regular, in: shape)
            .clipShape(shape)
            .overlay { if !filled { shape.strokeBorder(Ink.text.opacity(0.07), lineWidth: 0.5) } }
            .background { shape.fill(Ink.paper).shadow(color: Ink.text.opacity(0.07), radius: 1.5, y: 1) }
    }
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
            .modifier(TopGlass(shape: Circle()))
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
        .modifier(TopGlass(shape: Capsule(), filled: filled))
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

/// A closed stack on a 148pt box, so three fit across a phone. Every dither pixel is one point, so it is drawn at this
/// size and never scaled. Three layers: the pages, the newest note's title and lines written on the front one, and the
/// band with the count in a square box. The writing does not grow with the phone's text size.
struct SmallStack: View {
    let title: String
    let lines: [String]
    let count: Int
    /// The band's place: 56, 76, 96, 116 or 128.
    let band: Int
    /// Selected in edit mode: the count becomes a tick.
    var selected = false
    private static let tops: [Int: CGFloat] = [56: 41, 76: 59, 96: 78, 116: 96, 128: 107]

    var body: some View {
        let y = Self.tops[band] ?? 78
        ZStack(alignment: .topLeading) {
            Image("mid-\(band)").interpolation(.none).resizable().frame(width: 148, height: 148)
            Text(title).font(.custom("Newsreader-SemiBold", fixedSize: 11.5)).foregroundStyle(Ink.ink).lineLimit(1)
                .frame(width: 76, height: 13, alignment: .leading).offset(x: 36, y: 19)
            FrontLines(lines: lines, top: 36, bottom: 127, band: y...(y + 22), gap: 3, size: 8, pitch: 10.5, width: 76, color: Ink.soft)
                .offset(x: 36)
            Rectangle().fill(Ink.paper).frame(width: 104, height: 22).offset(x: 22, y: y)
            Image("mid-band").interpolation(.none).resizable().frame(width: 104, height: 22).offset(x: 22, y: y)
            Group {
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Ink.ink)
                        .frame(width: 18, height: 18).background(Ink.paper)
                        .frame(width: 123, alignment: .trailing).offset(y: y + 2)
                } else {
                    Text("\(count)").font(.custom("Geist-SemiBold", fixedSize: 10)).monospacedDigit().foregroundStyle(Ink.ink)
                        .padding(.horizontal, 2).frame(minWidth: 14).frame(height: 14).background(Ink.paper)
                        .frame(width: 121, alignment: .trailing).offset(y: y + 4)
                }
            }
        }
        // The last six points of the drawing hold only a few dots of shadow; the name may come up under them.
        .frame(width: 148, height: 142, alignment: .top)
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

/// What scrolls under the bottom bar goes into the paper over a short stretch just above it.
struct BottomFade: View {
    /// From the bottom of the safe area to just under the top of the bar.
    var solid: CGFloat = 60
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: [
                .init(color: Ink.paper.opacity(0), location: 0),
                .init(color: Ink.paper.opacity(0.12), location: 0.2),
                .init(color: Ink.paper.opacity(0.4), location: 0.42),
                .init(color: Ink.paper.opacity(0.74), location: 0.66),
                .init(color: Ink.paper.opacity(0.94), location: 0.86),
                .init(color: Ink.paper, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(height: 45)
            Ink.paper.frame(height: solid)
        }
        .background(alignment: .bottom) { Ink.paper.frame(height: 80).offset(y: 80) }
        .allowsHitTesting(false)
    }
}

/// The square box that is ticked when a note is selected.
struct TickBox: View {
    let on: Bool
    var size: CGFloat = 22
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(on ? Ink.ink : Ink.card)
            .overlay { if !on { RoundedRectangle(cornerRadius: size * 0.27, style: .continuous).strokeBorder(Ink.box, lineWidth: 1.5) } }
            .overlay { Image(systemName: "checkmark").font(.system(size: size * 0.54, weight: .bold)).foregroundStyle(Ink.card).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.5) }
            .frame(width: size, height: size)
            .animation(.spring(duration: 0.26, bounce: 0.3), value: on)
            .accessibilityHidden(true)
    }
}

/// A white card. Selected, it stays white with black text and gets a thin blue edge.
struct CardFace: ViewModifier {
    let on: Bool
    let radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(Ink.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(on ? Ink.ink : Ink.cardRule, lineWidth: on ? 1.5 : 1))
            .shadow(color: Ink.ink.opacity(on ? 0.12 : 0.06), radius: 10, y: 7)
            .animation(.easeOut(duration: 0.18), value: on)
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // The tint runs a little past the words, so a line without a box still answers as a whole.
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ink.text.opacity(configuration.isPressed ? 0.05 : 0)).padding(.horizontal, -10))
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
