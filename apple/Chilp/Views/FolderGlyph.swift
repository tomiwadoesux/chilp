import SwiftUI

/// His folder: a blue back with a tab, three pages standing out of it at slightly different angles, and a frosted front with the
/// count on it. Under a finger the front tips open and the pages rise. Measures are hundredths of its width, as on board 9.
struct FolderGlyph: View {
    @Environment(\.pressedDown) private var pressed
    @Environment(\.accessibilityReduceMotion) private var calm
    let pages: [Page]
    let count: Int
    var size: CGFloat = 104
    var open = false
    struct Page { var title: String; var words: String }

    var body: some View {
        let u = size / 100, wide = open || pressed
        ZStack(alignment: .topLeading) {
            Ellipse().fill(Ink.ink.opacity(0.22)).frame(width: 80 * u, height: 9 * u).blur(radius: 4 * u).offset(x: 10 * u, y: 89 * u)
            FolderBack().fill(Ink.ink).frame(width: size, height: size)
            ForEach(Array(pages.prefix(3).enumerated()), id: \.offset) { i, p in page(i, p, u, wide) }
            front(u, wide)
        }
        .frame(width: size, height: size)
        .animation(calm ? nil : .spring(duration: 0.35, bounce: 0.15), value: wide)
        .accessibilityHidden(true)
    }

    private func page(_ i: Int, _ p: Page, _ u: CGFloat, _ wide: Bool) -> some View {
        let x: [CGFloat] = [12, 33.5, 55], y: [CGFloat] = [19, 11, 18], turn: [Double] = [-9, 1.5, 10], rise: [CGFloat] = [5, 7.5, 5]
        return VStack(alignment: .leading, spacing: 1.6 * u) {
            Text(p.title).font(Face.ui(4.6 * u, .semibold)).foregroundStyle(Ink.ink).lineLimit(1)
            Text(p.words).font(Face.ui(4 * u)).foregroundStyle(Ink.soft).lineSpacing(0.9 * u).lineLimit(7)
        }
        .padding(.horizontal, 3.4 * u).padding(.top, 3.6 * u)
        .frame(width: 33 * u, height: 46 * u, alignment: .topLeading)
        .background(LinearGradient(colors: [.white, Color(red: 0.969, green: 0.961, blue: 0.937)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 3.4 * u))
        .clipShape(RoundedRectangle(cornerRadius: 3.4 * u))
        .shadow(color: .black.opacity(0.32), radius: 2 * u, y: 1.2 * u)
        .rotationEffect(.degrees(turn[i]), anchor: .bottom)
        .offset(x: x[i] * u, y: (y[i] - (wide ? rise[i] : 0)) * u)
    }

    private func front(_ u: CGFloat, _ wide: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10.5 * u, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .background(.ultraThinMaterial.opacity(0.55), in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.6), lineWidth: 1))
            .overlay(alignment: .bottomTrailing) {
                if count > 0 { Text("\(count)")
                    .font(Face.ui(11, .semibold)).monospacedDigit().foregroundStyle(Ink.ink)
                    .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19)
                    .background(Ink.paper, in: Capsule())
                    .padding(6 * u) }
            }
            .frame(width: 94 * u, height: 50 * u)
            .rotation3DEffect(.degrees(wide ? -38 : -18), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
            .offset(x: 3 * u, y: 44 * u)
    }
}

/// Lets a drawing know that the button it sits in is being pressed.
private struct PressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var pressedDown: Bool { get { self[PressedKey.self] } set { self[PressedKey.self] = newValue } } }
struct FolderPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.pressedDown, configuration.isPressed).scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(duration: 0.3, bounce: 0), value: configuration.isPressed)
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
