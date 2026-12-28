import SwiftUI

// How things open. A note grows out of the small page that was tapped. A stack's page slides in from the right, while the
// stack's own picture flies up to its place beside the name.

extension EnvironmentValues {
    @Entry var zoom: Namespace.ID? = nil
    /// Which page a note is being shown on, so it goes back to the right one.
    @Entry var zoomPage = ""
}

private struct GrowsInto: ViewModifier {
    @Environment(\.zoom) private var zoom
    @Environment(\.zoomPage) private var page
    let id: String
    let radius: CGFloat
    func body(content: Content) -> some View {
        if let zoom {
            content.matchedTransitionSource(id: page + id, in: zoom) { $0.clipShape(RoundedRectangle(cornerRadius: radius)) }
        } else { content }
    }
}

extension View {
    /// The note `id` grows out of this when it is opened from here.
    func growsInto(_ id: String, radius: CGFloat = 10) -> some View { modifier(GrowsInto(id: id, radius: radius)) }
}

/// A stack on its way between where it was tapped and the top of its page.
struct Flight: Equatable {
    let name: String
    let from: CGPoint
    var back = false
}

/// Over everything: the stack in the air.
struct FlightLayer: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        GeometryReader { g in
            if let f = model.flight {
                let o = g.frame(in: .global).origin
                FlyingStack(flight: f, from: CGPoint(x: f.from.x - o.x, y: f.from.y - o.y), to: CGPoint(x: 11.5 - o.x, y: model.slotTop - 5 - o.y))
                    .id(f.name + (f.back ? "<" : ">"))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct FlyingStack: View {
    @Environment(AppModel.self) private var model
    let flight: Flight
    let from: CGPoint, to: CGPoint
    @State private var t: CGFloat

    init(flight: Flight, from: CGPoint, to: CGPoint) {
        self.flight = flight; self.from = from; self.to = to
        _t = State(initialValue: flight.back ? 1 : 0)
    }

    var body: some View {
        let notes = model.notesIn(flight.name)
        SmallStack(title: notes.first?.title ?? "", lines: notes.first?.lines ?? [], count: notes.count, band: model.bandOf(flight.name), selected: false)
            .modifier(Air(t: t, from: from, to: to))
            .onAppear {
                withAnimation(.spring(duration: 0.5, bounce: 0)) { t = flight.back ? 0 : 1 } completion: { if model.flight == flight { model.flight = nil } }
            }
    }

    /// Up in a slight curve, getting smaller as it goes.
    struct Air: ViewModifier, Animatable {
        var t: CGFloat
        let from: CGPoint, to: CGPoint
        var animatableData: CGFloat { get { t } set { t = newValue } }
        func body(content: Content) -> some View {
            content.scaleEffect(1 - 0.52 * t, anchor: .topLeading)
                .offset(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t - 26 * t * (1 - t))
        }
    }
}
