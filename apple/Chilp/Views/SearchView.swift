import SwiftUI
import ChilpCore

/// Search is something you ask. White grows out of the field, the words show large as they are said, then they go to
/// the top and the notes that answer come up under them. The keyboard is there for typing.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var calm
    enum Mode { case hear, type, found }

    /// Where the white starts. Nil when Search was asked for by voice, or came back from a note.
    let from: CGRect?
    @State private var mode: Mode
    @State private var said: String
    @State private var typed: String
    @State private var grown: Bool
    @State private var began = false
    @FocusState private var keyboard: Bool

    init(query: String, from: CGRect?) {
        self.from = from
        _mode = State(initialValue: query.isEmpty ? .hear : .found)
        _said = State(initialValue: query)
        _typed = State(initialValue: Find.words(query).joined(separator: " "))
        _grown = State(initialValue: from == nil || !query.isEmpty)
    }

    struct Hit: Identifiable { let note: Note; let score: Int; var id: String { note.id } }

    /// The words to look for, as far as they have been said or typed.
    var asked: [String] {
        switch mode {
        case .hear: return Find.words((model.asked + [model.liveTranscript]).joined(separator: " "))
        default: return typed.trimmingCharacters(in: .whitespaces).isEmpty ? [] : Find.words(typed)
        }
    }
    var hits: [Hit] {
        let q = asked
        guard !q.isEmpty else { return [] }
        var found: [Hit] = []
        for n in model.notes {
            let score = Find.score(title: n.title, lines: n.lines, asked: q)
            if score > 0 { found.append(Hit(note: n, score: score)) }
        }
        // The best answer first. When two are as good, the newer one.
        found.sort { (a: Hit, b: Hit) -> Bool in
            if a.score != b.score { return a.score > b.score }
            return a.note.updatedAt > b.note.updatedAt
        }
        return Array(found.prefix(30))
    }

    var body: some View {
        let hits = self.hits
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            if let back = model.searchBack, from != nil, mode == .hear || !grown {
                Image(uiImage: back).resizable().ignoresSafeArea()
                    .blur(radius: grown && !calm ? 9 : 0)
                    .scaleEffect(grown && !calm ? 0.97 : 1, anchor: UnitPoint(x: 0.42, y: 0.94))
                    .accessibilityHidden(true)
            }
            Veil(from: from ?? .zero, t: grown ? 1 : 0)
                .fill(mode == .hear ? Color.white.opacity(0.95) : Ink.paper)
                .ignoresSafeArea()
                .animation(.easeOut(duration: 0.35), value: mode)

            Group {
                switch mode {
                case .hear: hearing(hits.count)
                case .type, .found: results(hits)
                }
            }
            .opacity(grown ? 1 : 0)

            if mode != .hear { BottomFade() }
            bar
        }
        .overlay(alignment: .top) {
            // Over the white there is nothing to scroll, so the button stands on its own.
            if mode == .hear { TopBar { back } trailing: { EmptyView() }.opacity(grown ? 1 : 0) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !began else { return }
            began = true
            guard !grown || said.isEmpty else { return }
            withAnimation(calm ? .easeOut(duration: 0.2) : .timingCurve(0.3, 0.7, 0.2, 1, duration: 0.5)) { grown = true }
            if mode == .hear { model.askStart() }
        }
        .onDisappear { model.askCancel() }
        .onChange(of: model.phase) { _, now in
            // No microphone, or it gave up: the keyboard takes over.
            if case .error = now, mode == .hear { typeInstead() }
        }
        .onChange(of: model.searchQuery) { _, q in
            guard !q.isEmpty else { return }
            said = q; typed = Find.words(q).joined(separator: " ")
            withAnimation(.house) { mode = .found }
        }
        .sensoryFeedback(.selection, trigger: mode)
    }

    // MARK: asking

    func hearing(_ n: Int) -> some View {
        let words = (model.asked + [model.liveTranscript]).joined(separator: " ").split(separator: " ").map(String.init)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(Ink.live).frame(width: 8, height: 8)
                Text(model.phase == .listening ? (words.isEmpty || n == 0 ? "Searching as you talk" : "\(n) note\(n == 1 ? "" : "s") so far") : "One moment")
                    .font(Face.ui(13)).foregroundStyle(Ink.soft).contentTransition(.numericText())
            }
            ZStack(alignment: .topLeading) {
                Text("What are you looking for?").font(Face.serif(31)).foregroundStyle(Ink.text.opacity(0.35)).opacity(words.isEmpty ? 1 : 0)
                WordFlow(gap: 8, line: 38) {
                    ForEach(Array(words.enumerated()), id: \.offset) { _, w in
                        Text(w).font(Face.serif(31)).foregroundStyle(Ink.text).tracking(-0.3).transition(.blurReplace)
                    }
                }
                .animation(.easeOut(duration: 0.26), value: words.count)
            }
            .frame(minHeight: 76, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.bottom, 220)
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    // MARK: what was found

    func results(_ hits: [Hit]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !asked.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 12))
                        Text(hits.isEmpty ? "No notes" : "\(hits.count) note\(hits.count == 1 ? "" : "s")").font(Face.ui(13))
                    }
                    .foregroundStyle(Ink.soft).padding(.horizontal, 4)
                }
                Text(asked.isEmpty ? "What are you looking for?" : (mode == .found && !said.isEmpty ? said : typed))
                    .font(Face.serif(26)).foregroundStyle(asked.isEmpty ? Ink.text.opacity(0.35) : Ink.text)
                    .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 16)
                if hits.isEmpty && !asked.isEmpty {
                    Text("Nothing with \(asked.map { "“\($0)”" }.joined(separator: " or ")) in it yet.").font(Face.ui(15)).foregroundStyle(Ink.soft).padding(.horizontal, 4)
                }
                ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                    Button { keyboard = false; model.path.append(.note(h.note.id)) } label: { if i == 0 { best(h.note) } else { row(h.note) } }
                        .buttonStyle(Press(scale: 0.985))
                        .modifier(RiseIn(order: i + 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .softTop { TopBar { back } trailing: { EmptyView() } }
        .transition(.opacity)
    }

    /// The note that answers best, as a page.
    func best(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(n.title).font(Face.serif(22, bold: true)).foregroundStyle(Ink.text).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            passage(n, around: true).font(Face.serif(18)).lineSpacing(5).multilineTextAlignment(.leading).lineLimit(5)
            place(n)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 15)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.rule, lineWidth: 1))
        .shadow(color: Ink.ink.opacity(0.08), radius: 11, y: 8)
        .padding(.bottom, 20)
    }

    func row(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(n.title).font(Face.ui(16, .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            passage(n, around: false).font(Face.serif(18)).lineSpacing(4).multilineTextAlignment(.leading).lineLimit(3)
            place(n).padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 15).padding(.bottom, 16)
        .overlay(alignment: .top) { Rectangle().fill(Ink.rule).frame(height: 1) }
        .contentShape(Rectangle())
    }

    func place(_ n: Note) -> some View {
        HStack(spacing: 4) { StackIcon(size: 13, line: 2); Text(n.folder).font(Face.ui(13)) }.foregroundStyle(Ink.soft)
    }

    /// The line that answers, with the word marked. Around it, in grey, the lines before and after.
    func passage(_ n: Note, around: Bool) -> Text {
        let q = asked, lines = n.lines, gap = n.isWritten ? (n.kind == "poem" ? " / " : " ") : ", "
        guard let at = lines.firstIndex(where: { l in l.split(separator: " ").contains { Find.same(String($0), q) } }) else {
            return Text(lines.prefix(4).joined(separator: gap)).foregroundStyle(Ink.hint)
        }
        var out = AttributedString()
        func add(_ s: String, _ c: Color) { var a = AttributedString(s); a.foregroundColor = c; out += a }
        if around, at > 0 { add(lines[at - 1] + gap, Ink.hint) }
        for (i, w) in lines[at].split(separator: " ").enumerated() {
            if i > 0 { add(" ", Ink.text) }
            var a = AttributedString(String(w)); a.foregroundColor = Ink.text
            if Find.same(String(w), q) { a.backgroundColor = Ink.mark }
            out += a
        }
        if around, at + 1 < lines.count { add(gap + lines[at + 1], Ink.hint) }
        return Text(out)
    }

    // MARK: the bar

    var back: some View {
        Button { close() } label: { ChipIcon(systemName: "chevron.left") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back")
    }

    var bar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(mode == .hear ? Ink.soft : Ink.ink)
                if mode == .hear {
                    Text("Type instead").font(Face.ui(16)).foregroundStyle(Ink.soft)
                    Spacer(minLength: 0)
                    Image(systemName: "keyboard").font(.system(size: 15)).foregroundStyle(Ink.ink)
                } else {
                    TextField("Search anything", text: $typed)
                        .font(Face.ui(16)).foregroundStyle(Ink.text)
                        .focused($keyboard).submitLabel(.search).autocorrectionDisabled()
                        .onChange(of: typed) { if keyboard { mode = .type; said = "" } }
                    if !typed.isEmpty {
                        Button { typed = ""; said = ""; mode = .type; keyboard = true } label: {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Ink.soft)
                                .frame(width: 22, height: 22).background(Ink.text.opacity(0.1), in: Circle()).contentShape(Rectangle().inset(by: -8))
                        }
                        .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Clear search")
                    }
                }
            }
            .padding(.leading, 16).padding(.trailing, mode == .hear ? 14 : 10).frame(height: 44)
            .glassEffect(.regular, in: .capsule)
            .contentShape(Capsule())
            .onTapGesture { if mode == .hear { typeInstead() } else { keyboard = true } }
            .accessibilityElement(children: mode == .hear ? .ignore : .contain)
            .accessibilityLabel(mode == .hear ? "Type instead" : "Search")
            .accessibilityAddTraits(mode == .hear ? .isButton : [])

            MicKey(face: mode == .hear ? .stop : .mic, label: mode == .hear ? "Stop" : "Ask again",
                   tap: { if mode == .hear { finish() } else { listen() } }, hold: { listen() }, letGo: { finish() })
        }
        .padding(.horizontal, 16).padding(.bottom, 10)
    }

    func listen() {
        keyboard = false; said = ""; typed = ""
        withAnimation(.easeOut(duration: 0.28)) { mode = .hear }
        model.askStart()
    }

    /// The question goes to the top and the answers come up. Nothing heard means there was no question.
    func finish() {
        Task {
            let heard = await model.askStop()
            guard mode == .hear else { return }
            if heard.isEmpty { close(); return }
            said = heard.prefix(1).uppercased() + heard.dropFirst()
            typed = Find.words(heard).joined(separator: " ")
            withAnimation(.spring(duration: 0.5, bounce: 0.1)) { mode = .found }
        }
    }

    func typeInstead() {
        model.askCancel()
        withAnimation(.easeOut(duration: 0.28)) { mode = .type }
        Task { try? await Task.sleep(for: .milliseconds(80)); keyboard = true }
    }

    /// The white runs back into the field it came from.
    func close() {
        keyboard = false
        model.askCancel()
        guard from != nil, model.searchBack != nil, !calm else { dismiss(); return }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.34)) { grown = false } completion: {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { if model.path.last == .search { model.path.removeLast() } }
            model.searchBack = nil
        }
    }
}

/// The white of Search: the field's own shape, growing until it is the screen.
struct Veil: Shape {
    let from: CGRect
    var t: CGFloat
    var animatableData: CGFloat { get { t } set { t = newValue } }
    func path(in r: CGRect) -> Path {
        if t >= 1 { return Path(r) }
        if t <= 0 || from == .zero { return Path() }
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
        let box = CGRect(x: mix(from.minX, r.minX), y: mix(from.minY, r.minY), width: mix(from.width, r.width), height: mix(from.height, r.height))
        return Path(roundedRect: box, cornerRadius: max(0, from.height / 2 * (1 - t * t)), style: .continuous)
    }
}
