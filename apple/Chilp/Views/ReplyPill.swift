import SwiftUI

/// The one line the app says back, on every screen, just above the bottom bar (board 32). It only ever says what it did,
/// what it is asking, or what can be said next. It never remarks on what was written.
///
/// A red cursor at its left blinks while the app is listening and goes grey when it has stopped. The words type in over
/// about half a second, with three light taps as they start and one firm tap as they finish. A question gets one Yes.
/// After a while with nothing said, it shows three things that would work on this screen.
struct ReplyPill: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    /// The note on screen, so Undo knows what to take back. Empty on list screens.
    var noteId = ""

    @State private var shown = ""
    @State private var typed = 0
    @State private var typing: Task<Void, Never>?
    @State private var tapsLeft = 0
    @State private var hint: String?
    /// While the mic is on, a reply is shown for a few seconds as it lands, then the live words come back.
    @State private var freshReply = ""
    @State private var fading: Task<Void, Never>?

    private var problem: String? { if case .error(let e) = model.phase { return e }; return nil }
    private var busy: Bool { model.phase == .transcribing || model.phase == .thinking }
    private var listening: Bool { model.phase == .listening }
    private var asks: Bool { model.lastNote.hasSuffix("?") }
    /// Yes only answers a yes-or-no question; "which one?" wants a name.
    private var yesable: Bool { asks && model.lastNote.range(of: "\\b(?:which|what|who|where|when|how)\\b", options: [.regularExpression, .caseInsensitive]) == nil }
    private var canUndo: Bool { problem == nil && !busy && !model.change.isEmpty && !asks }

    /// What the pill should say right now.
    private var line: String {
        if let problem { return problem }
        if listening { return freshReply }
        if busy { return "" }
        if !model.lastNote.isEmpty { return model.lastNote }
        if !model.change.isEmpty { return model.change }
        return ""
    }

    var body: some View {
        let text = line
        let hinting = text.isEmpty && !busy && hint != nil
        shell(text: text, hinting: hinting)
            .animation(.house, value: text.isEmpty)
            .animation(.house, value: listening)
            .modifier(Feel(tapsLeft: tapsLeft, typed: typed, count: shown.count, calm: calm, lastNote: model.lastNote))
            .onChange(of: text, initial: true) { _, new in type(new) }
            .onChange(of: model.lastNote) { _, new in landed(new) }
            .onChange(of: listening) { _, on in if !on { fading?.cancel(); freshReply = "" } }
            .task(id: "\(model.lastNote)|\(model.phase)|\(model.change)") { await tidy() }
    }

    /// The pill itself, when there is something to show.
    @ViewBuilder
    private func shell(text: String, hinting: Bool) -> some View {
        ZStack {
            if !text.isEmpty || listening || busy || hinting {
                pill(text: text, hinting: hinting)
                    .padding(.leading, 14).padding(.trailing, canUndo || yesable ? 6 : 16).padding(.vertical, 10)
                    .frame(minHeight: 44)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    .overlay(alignment: .topTrailing) { taps }
                    .contentShape(.rect(cornerRadius: 22))
                    // A tap on the pill while it listens ends the talk (board 32).
                    .onTapGesture { if listening { model.stopListening() } }
                    .transition(.opacity.combined(with: .offset(y: 8)))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(hinting ? "You can say" : listening ? "Listening" : text)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    /// A reply that lands while the mic is on shows for a moment, then gives the line back to the live words.
    private func landed(_ new: String) {
        fading?.cancel()
        guard listening, !new.isEmpty else { freshReply = ""; return }
        freshReply = new
        fading = Task {
            try? await Task.sleep(for: .seconds(new.hasSuffix("?") ? 10 : 4))
            guard !Task.isCancelled else { return }
            withAnimation(.house) { freshReply = "" }
        }
    }

    /// A change stays while it can be undone. Anything else is read, then out of the way. Then, after quiet, three hints.
    private func tidy() async {
        hint = nil
        guard model.phase == .idle else { return }
        if model.change.isEmpty, !model.lastNote.isEmpty {
            try? await Task.sleep(for: .seconds(asks ? 12 : 5))
            guard !Task.isCancelled, model.phase == .idle, model.change.isEmpty else { return }
            withAnimation(.house) { model.transcript = ""; model.lastNote = "" }
        }
        // Nothing said for a while: three things that would work here.
        try? await Task.sleep(for: .seconds(model.lastNote.isEmpty && model.change.isEmpty ? 20 : 40))
        guard !Task.isCancelled, model.phase == .idle, model.lastNote.isEmpty else { return }
        withAnimation(.house) { hint = model.hints().joined(separator: " · ") }
        try? await Task.sleep(for: .seconds(12))
        guard !Task.isCancelled else { return }
        withAnimation(.house) { hint = nil }
    }

    /// Three light taps as the line starts, one firm tap as it is written, a warning for a question.
    private struct Feel: ViewModifier {
        let tapsLeft: Int, typed: Int, count: Int, calm: Bool, lastNote: String
        func body(content: Content) -> some View {
            content
                .sensoryFeedback(.impact(weight: .light), trigger: tapsLeft) { old, new in new < old && new > 0 }
                .sensoryFeedback(.impact(weight: .medium), trigger: typed) { _, new in new > 0 && new == count && !calm && Prefs.written }
                .sensoryFeedback(.warning, trigger: lastNote) { _, new in new.hasSuffix("?") }
        }
    }

    /// The cursor, the words, and the one button.
    @ViewBuilder
    private func pill(text: String, hinting: Bool) -> some View {
        let done = typed >= text.count
        HStack(spacing: 10) {
            Cursor(on: listening, size: 16, line: 20).frame(width: 4)
            words(text: text, hinting: hinting)
                .font(Face.ui(15))
                .lineLimit(asks ? 3 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(nil, value: typed)
            if yesable && !text.isEmpty && done {
                pillButton("Yes") { model.heard("yes") }
            } else if canUndo && done {
                pillButton("Undo") { withAnimation(.house) { model.undoLast(noteId) } }
            }
        }
    }

    @ViewBuilder
    private func words(text: String, hinting: Bool) -> some View {
        if hinting, let hint {
            Text(hintText(hint)).foregroundStyle(Ink.soft)
        } else if busy && text.isEmpty {
            Text("Writing").foregroundStyle(Ink.soft)
        } else if listening && text.isEmpty {
            let live = model.liveTranscript
            Text(live.isEmpty ? "Listening" : live).foregroundStyle(live.isEmpty ? Ink.soft : Ink.text).lineLimit(1)
        } else {
            Text(typedText).foregroundStyle(Ink.text)
        }
    }

    /// The words so far, while they type in.
    private var typedText: AttributedString {
        let s = shown
        let n = min(typed, s.count)
        var a = AttributedString(String(s.prefix(n)))
        if let dot = s.firstIndex(of: "."), s.distance(from: s.startIndex, to: dot) < 28 {
            let head = min(n, s.distance(from: s.startIndex, to: dot) + 1)
            if head > 0, let r = a.range(of: String(s.prefix(head))) { a[r].font = Face.ui(15, .semibold) }
        }
        return a
    }

    private func hintText(_ h: String) -> AttributedString {
        var a = AttributedString("You can say: " + h)
        for part in h.components(separatedBy: " · ") where !part.isEmpty {
            if let r = a.range(of: part) { a[r].foregroundColor = Ink.text; a[r].font = Face.ui(15, .medium) }
        }
        return a
    }

    private func pillButton(_ t: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(t).font(Face.ui(14, .semibold)).foregroundStyle(Ink.ink)
                .padding(.horizontal, 14).frame(height: 32)
                .overlay(Capsule().strokeBorder(Ink.ink.opacity(0.18), lineWidth: 1))
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(Press())
        .transition(.opacity)
    }

    /// Three small dots that flash as the taps land, top right of the pill.
    private var taps: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Ink.ink).frame(width: 5, height: 5).opacity(tapsLeft > 0 && i >= 3 - tapsLeft ? 0.85 : 0)
            }
        }
        .offset(x: -8, y: -7)
        .animation(.easeOut(duration: 0.15), value: tapsLeft)
        .accessibilityHidden(true)
    }

    /// The line types in, one letter every 18 ms. With Reduce Motion it is simply there.
    private func type(_ new: String) {
        typing?.cancel()
        guard !new.isEmpty else { shown = ""; typed = 0; tapsLeft = 0; return }
        shown = new
        if calm { typed = new.count; return }
        typed = 0
        typing = Task {
            if Prefs.buzzes { for n in stride(from: 3, through: 1, by: -1) { tapsLeft = n; try? await Task.sleep(for: .milliseconds(90)) } }
            tapsLeft = 0
            for i in 1...new.count {
                try? await Task.sleep(for: .milliseconds(18))
                if Task.isCancelled { return }
                typed = i
            }
        }
    }
}
