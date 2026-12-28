import SwiftUI

/// Where the New note button is: at rest, open into mic and pen, listening, asking Search something, or handing over to the next page.
enum Compose { case idle, open, hear, ask, solid }

/// A list screen with the New note button on it. The screen stays in place; a circle of blur and white grows
/// out of the button and covers it, and closing runs the same circle back into the button.
struct ComposeHost<Stage: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    /// Only the screen on top answers; the ones under it stay as they were.
    var active: Bool
    /// The button asks Search again instead of making a note.
    var search = false
    @ViewBuilder var stage: Stage
    @State private var button = CGPoint.zero
    @State private var frame = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The new note is put on top while the white still covers this screen, so it stays covered until the note is there.
    var state: Compose { search && model.compose == .solid ? .idle : active || model.compose == .solid ? model.compose : .idle }
    var away: Bool { state != .idle }

    var body: some View {
        ZStack(alignment: .bottom) {
            stage
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !away { frame = $0 } }
                .scaleEffect(away && !calm ? 0.97 : 1, anchor: UnitPoint(x: (button.x - frame.minX) / max(1, frame.width), y: (button.y - frame.minY) / max(1, frame.height)))
                .animation(active ? .spring(duration: away ? 0.5 : 0.36, bounce: 0) : nil, value: away)
                .allowsHitTesting(!away)
                .accessibilityHidden(away)
            Bloom(state: state == .ask ? .hear : state, center: button, calm: calm, jump: !active)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if state == .open || state == .hear {
                Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                    .onTapGesture { model.composeCancel() }
                    .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel("Close New note")
            }
            if state == .ask {
                Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { model.askCancel() }.accessibilityHidden(true)
            }
            Heard(on: state == .hear)
            Asking(on: state == .ask)
            if !model.editing {
                HStack {
                    Spacer()
                    ComposeButton(state: state, search: search) { button = $0 }
                }
                .padding(.horizontal, 16).padding(.bottom, 10)
            }
        }
        // Listening has its own, firmer tap, felt when the recording has really begun.
        .sensoryFeedback(.impact(weight: .light), trigger: state) { _, new in new == .open }
        .sensoryFeedback(.success, trigger: state) { old, new in new == .solid && old != .ask && Prefs.written }
    }
}

/// The blue button. Tap: it turns into the mic with a pen above it. Hold, or tap the mic: it listens.
struct ComposeButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    let state: Compose
    var search = false
    /// Tells where the button really is, so the circle can start from it.
    let found: (CGPoint) -> Void

    var body: some View {
        VStack(spacing: 12) {
            Button { model.composePen() } label: {
                Image(systemName: "pencil").font(.system(size: 21, weight: .medium)).foregroundStyle(Ink.ink)
                    .frame(width: 56, height: 56)
                    .background(Color.white.opacity(0.72), in: Circle())
                    .glassEffect(.regular, in: .circle)
                    .contentShape(Circle())
            }
            .buttonStyle(Press(scale: 0.92))
            .shadow(color: Ink.ink.opacity(0.16), radius: 12, y: 8)
            .accessibilityLabel("Type a new note")
            .scaleEffect(state == .open || calm ? 1 : 0.6)
            .opacity(state == .open ? 1 : 0)
            .animation(.easeOut(duration: 0.2), value: state == .open)
            // Open, it lies exactly where it is laid out, so a finger finds it where the eye does. Closed, it waits behind the button.
            .offset(y: state == .open || calm ? 0 : 68)
            .animation(calm ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.3), value: state == .open)
            .allowsHitTesting(state == .open)
            .accessibilityHidden(state != .open)
            .zIndex(0)

            Group {
            if search || state == .ask {
                MicKey(face: state == .ask ? .stop : .mic, label: state == .ask ? "Stop" : "Ask again", always: true,
                       tap: { if state == .ask { model.askDone() } else { model.seek() } }, hold: { model.seek() }, letGo: { model.askLetGo() })
            } else {
            MicKey(face: state == .idle ? .new : state == .hear ? .stop : .mic,
                   label: state == .hear ? "Stop" : state == .open ? "Say a new note" : "New note",
                   tap: {
                       switch state {
                       case .idle: model.composeOpen()
                       case .open: model.composeListen()
                       case .hear: model.composeFinish()
                       case .ask, .solid: break
                       }
                   },
                   hold: { model.composeListen() },
                   letGo: { model.composeLetGo() },
                   // On the open mic a tap means listen, which it is already doing. On New note a tap means open.
                   slip: { if model.heldFromRest { model.composeCancel(); model.composeOpen() } })
            }
            }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { found(CGPoint(x: $0.midX, y: $0.midY)) }
                .zIndex(1)
        }
        .frame(width: 56)
    }
}

/// The round button itself, the same one on every screen. A tap is a tap. Held for a quarter of a second it starts
/// listening, turns red and swells so it can be seen around the finger; letting go finishes.
struct MicKey: View {
    enum Face { case new, mic, stop }
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    let face: Face
    let label: String
    /// A tap starts it whatever Settings says.
    var always = false
    let tap: () -> Void
    let hold: () -> Void
    let letGo: () -> Void
    /// A quick tap that was taken for a hold because the phone was busy: carry on as the tap would have.
    var slip: () -> Void = {}
    @GestureState private var pressing = false
    @State private var held = false
    @State private var strayed = false
    @State private var wait: Task<Void, Never>?
    /// How long the finger was really down, by the screen's own clock.
    @State private var landed: Date?
    @State private var down: TimeInterval = 1

    var red: Bool { face == .stop || held }
    var size: CGFloat {
        if held { return 1.7 }
        if calm { return 1 }
        return (pressing ? 0.93 : 1) * (face == .stop ? 1.08 : 1)
    }

    var body: some View {
        ZStack {
            glyph("square.and.pencil", on: face == .new && !held)
            glyph("mic.fill", on: face == .mic || held)
            glyph("stop.fill", on: face == .stop && !held)
        }
        .frame(width: 56, height: 56)
        .background(red ? Ink.live : Ink.ink, in: Circle())
        .shadow(color: (red ? Ink.live : Ink.ink).opacity(0.28), radius: 12, y: 8)
        .contentShape(Circle())
        .scaleEffect(size)
        // Swollen, it leans away from the corner so all of it stays on the screen.
        .offset(x: held ? -9 : 0, y: held ? -11 : 0)
        .animation(calm ? .easeOut(duration: 0.15) : held ? .spring(duration: 0.32, bounce: 0.38) : pressing ? .easeOut(duration: 0.08) : .spring(duration: 0.35, bounce: 0.4), value: size)
        .animation(.easeOut(duration: 0.2), value: red)
        .gesture(DragGesture(minimumDistance: 0)
            .updating($pressing) { _, on, _ in on = true }
            .onChanged {
                if landed == nil { landed = $0.time }
                strayed = abs($0.translation.width) > 60 || abs($0.translation.height) > 60
            }
            .onEnded { down = $0.time.timeIntervalSince(landed ?? $0.time); landed = nil })
        .onChange(of: pressing) { _, down in if down { pressed() } else { released() } }
        .accessibilityElement().accessibilityAddTraits(.isButton)
        .accessibilityLabel(label)
        .accessibilityAction { tap() }
    }

    func glyph(_ name: String, on: Bool) -> some View {
        Image(systemName: name).font(.system(size: 21, weight: .medium)).foregroundStyle(Ink.paper)
            .opacity(on ? 1 : 0).scaleEffect(on || calm ? 1 : 0.5).blur(radius: on || calm ? 0 : 3)
            .animation(.spring(duration: 0.3, bounce: 0.3), value: on)
    }

    func pressed() {
        strayed = false
        guard face != .stop else { return }
        model.warmMic()
        // "Tap only" in Settings: a long press is just a slow tap.
        guard Prefs.mode != 2 else { return }
        wait = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            held = true
            hold()
        }
    }

    func released() {
        wait?.cancel(); wait = nil
        let time = down
        down = 1; landed = nil
        if held { held = false; if time < 0.24 { slip() } else { letGo() }; return }
        // "Hold only" in Settings: the mic does not start on a tap.
        if !strayed, always || !(Prefs.mode == 1 && face == .mic) { tap() }
    }
}

/// Where the next word will go: a short red line that beats while the phone is listening, and goes grey when it has stopped.
struct Cursor: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let on: Bool
    var size: CGFloat = 32
    var line: CGFloat = 40
    var body: some View {
        Capsule().fill(on ? Ink.live : Ink.hint).frame(width: 3, height: size * 0.9)
            .phaseAnimator(on && !calm ? [1.0, 0.35] : [1.0]) { v, k in v.opacity(k).scaleEffect(y: 0.7 + 0.3 * k) } animation: { _ in .easeInOut(duration: 0.31) }
            .frame(width: 5, height: line)
            .animation(.easeOut(duration: 0.2), value: on)
            .accessibilityHidden(true)
    }
}

/// The words, large and black over the white, as they are said. They start in the middle of the screen and go down; a long
/// talk moves up, so its newest line always stays clear of the button.
struct Heard: View {
    @Environment(AppModel.self) private var model
    let on: Bool
    @State private var tall: CGFloat = 40

    var all: [String] { on ? (model.spoken + [model.liveTranscript]).joined(separator: " ").split(separator: " ").map(String.init) : [] }

    var body: some View {
        let words = all
        let from = max(0, words.count - 60)
        GeometryReader { g in
            WordFlow {
                ForEach(from..<words.count, id: \.self) { i in
                    Text(words[i]).font(Face.serif(32)).foregroundStyle(Ink.text).tracking(-0.2)
                        .transition(.blurReplace)
                }
                Cursor(on: model.phase == .listening).id("cursor")
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .offset(y: min(g.size.height * 0.42, g.size.height - 106 - tall))
            .animation(.easeOut(duration: 0.26), value: words.count)
            .animation(.easeOut(duration: 0.26), value: tall)
        }
        .padding(.horizontal, 24)
        .opacity(on ? 1 : 0)
        .animation(.easeOut(duration: 0.28), value: on)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(words.isEmpty ? (model.phase == .listening ? "Listening" : "One moment") : words.joined(separator: " "))
        .accessibilityHidden(!on)
    }
}

/// Asking Search something: the words start at the top, where the question stays once it is answered.
struct Asking: View {
    @Environment(AppModel.self) private var model
    let on: Bool

    var body: some View {
        let words = on ? (model.asked + [model.liveTranscript]).joined(separator: " ").split(separator: " ").map(String.init) : []
        ZStack(alignment: .topLeading) {
            WordFlow(gap: 8, line: 38) {
                ForEach(words.indices, id: \.self) { i in
                    Text(words[i]).font(Face.serif(31)).foregroundStyle(Ink.text).tracking(-0.3).transition(.blurReplace)
                }
                Cursor(on: model.phase == .listening, size: 31, line: 38).id("cursor")
                if words.isEmpty { Text("What are you looking for?").font(Face.serif(31)).tracking(-0.3).foregroundStyle(Ink.text.opacity(0.35)).id("hint") }
            }
            .animation(.easeOut(duration: 0.26), value: words.count)
            .padding(.horizontal, 24).padding(.top, 53)
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)

            TopBar {
                Button { model.askCancel() } label: { ChipIcon(systemName: "chevron.left") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back")
            } trailing: { EmptyView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottomLeading) {
            Button { model.askType() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                    Text("Type instead").font(Face.ui(16))
                    Spacer(minLength: 0)
                    Image(systemName: "keyboard").font(.system(size: 15)).foregroundStyle(Ink.ink)
                }
                .foregroundStyle(Ink.soft)
                .padding(.leading, 16).padding(.trailing, 14).frame(height: 44)
                .glassEffect(.regular, in: .capsule)
            }
            .buttonStyle(Press(scale: 0.98))
            .padding(.leading, 16).padding(.trailing, 82).padding(.bottom, 16)
        }
        .opacity(on ? 1 : 0)
        .animation(.easeOut(duration: 0.24), value: on)
        .allowsHitTesting(on)
        .accessibilityHidden(!on)
    }
}

/// Words side by side, wrapping onto 40pt lines.
struct WordFlow: Layout {
    var gap: CGFloat = 8
    var line: CGFloat = 40

    func place(_ width: CGFloat, _ subviews: Subviews) -> (spots: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0
        var spots: [CGPoint] = []
        for v in subviews {
            let w = v.sizeThatFits(.unspecified).width
            if x > 0, x + w > width { x = 0; y += line }
            spots.append(CGPoint(x: x, y: y))
            x += w + gap
        }
        return (spots, CGSize(width: width, height: y + line))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? 340, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(b.width, subviews).spots) {
            v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified)
        }
    }
}
