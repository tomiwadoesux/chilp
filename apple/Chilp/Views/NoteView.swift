import SwiftUI
import ChilpCore

/// One note, laid out plainly: one left edge, a bold title, text at 19 on a 26 line, and a blank line between parts.
struct NoteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.size) private var scale = 1.0
    let noteId: String
    /// Just made from what was said: its lines rise into place once.
    @State private var fresh: Bool
    init(noteId: String, fresh: Bool = false) { self.noteId = noteId; _fresh = State(initialValue: fresh) }
    @State private var showLog = false
    @State private var sorting = false
    @State private var confirmDelete = false
    @State private var typing = false
    @State private var draft = ""
    @FocusState private var keyboard: Bool

    var note: Note? { model.notes.first { $0.id == noteId } }
    var listening: Bool { model.phase == .listening }

    /// What to add between lines so that each one is 26 high at the normal size.
    func air(_ name: String, _ size: CGFloat, _ line: CGFloat) -> CGFloat {
        max(0, line * scale - (UIFont(name: name, size: size * scale)?.lineHeight ?? line * scale))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            ScrollViewReader { reader in
            ScrollView {
                if let note {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(note.title).font(Face.serif(28, bold: true)).foregroundStyle(Ink.text)
                        HStack(alignment: .center) {
                            Text(subtitle(note)).font(Face.ui(13)).foregroundStyle(Ink.soft)
                            Spacer()
                            if !note.list.items.isEmpty && !note.isWritten { sortButton(note) }
                        }
                        .padding(.top, 2).padding(.bottom, note.isWritten ? 14 : 10)

                        // Plain text: paragraphs in Newsreader. A poem: its own lines, in italic. A blank line between parts.
                        if note.isWritten {
                            VStack(alignment: .leading, spacing: 0) {
                                if note.kind == "text" {
                                    ForEach(Array(note.paragraphs.enumerated()), id: \.offset) { i, p in
                                        Text(p).font(Face.serif(19 * scale)).lineSpacing(air("Newsreader-Regular", 19, 26)).foregroundStyle(Ink.text)
                                            .padding(.top, i == 0 ? 0 : 26 * scale)
                                            .transition(.blurReplace)
                                    }
                                } else {
                                    ForEach(Array(note.poemLines.enumerated()), id: \.offset) { _, l in
                                        if l.isEmpty { Color.clear.frame(height: 26 * scale) }
                                        else {
                                            Text(l).font(Face.italic(19 * scale)).lineSpacing(air("Newsreader-Italic", 19, 28)).foregroundStyle(Ink.text)
                                                .frame(minHeight: 28 * scale, alignment: .leading).transition(.blurReplace)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { startTyping() }
                            .accessibilityHint("Double tap to type")
                        }

                        if note.list.items.isEmpty && note.body.isEmpty && !listening && !typing {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tap the mic and say it.").font(Face.serif(22)).foregroundStyle(Ink.text)
                                Text("Or tap here to type.").font(Face.ui(15)).foregroundStyle(Ink.soft)
                            }
                            .padding(.top, 14)
                        }

                        ForEach(note.isWritten ? [] : groups(note.list), id: \.title) { g in
                            if !g.title.isEmpty {
                                Text(g.title).font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.top, 14).padding(.bottom, 2)
                            }
                            ForEach(Array(g.items.enumerated()), id: \.element.id) { i, item in
                                HStack(spacing: 12) {
                                    Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 20 * scale, weight: .light)).foregroundStyle(Ink.ink)
                                        .contentTransition(.symbolEffect(.replace))
                                        .symbolEffect(.bounce, value: item.checked)
                                    Text(item.name)
                                        .font(Face.serif(19 * scale))
                                        .strikethrough(item.checked)
                                        .foregroundStyle(item.checked ? Ink.soft : Ink.text)
                                    Spacer()
                                    if let q = item.qty, !q.isEmpty { Text(q).font(Face.ui(13)).foregroundStyle(Ink.soft).monospacedDigit() }
                                }
                                .frame(minHeight: 36 * scale)
                                .contentShape(Rectangle())
                                .onTapGesture { model.toggleItem(noteId, item.id) }
                                .accessibilityAddTraits(item.checked ? [.isButton, .isSelected] : .isButton)
                                .modifier(SettleIn(order: i, on: fresh))
                                .transition(.blurReplace.combined(with: .offset(y: 6)))
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, typing ? 80 : listening ? 270 : 150)
                    // The empty page under the words: tap it to type.
                    .frame(maxWidth: .infinity, minHeight: 560, alignment: .top)
                    .background { Color.clear.contentShape(Rectangle()).onTapGesture { startTyping() }.accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel("Type here") }
                    .animation(.house, value: note.list)
                    .animation(.house, value: note.body)
                    .animation(.house, value: typing)
                    Color.clear.frame(height: 1).id("end")
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .softTop {
                TopBar {
                    BackChip()
                } trailing: {
                    Menu {
                        Button(note?.pinned == true ? "Unpin note" : "Pin note", systemImage: "pin") { model.togglePin(noteId) }
                        Menu("Move to stack", systemImage: "square.stack") {
                            ForEach(model.folders, id: \.name) { f in Button(f.name) { model.move(noteId, to: f.name) } }
                        }
                        if let note { ShareLink(item: note.plainText) { Label("Share", systemImage: "square.and.arrow.up") } }
                        Button("Copy as text", systemImage: "doc.on.doc") { if let note { UIPasteboard.general.string = note.plainText } }
                        Button("Session log", systemImage: "list.bullet.rectangle") { showLog = true }
                        Button("Delete note", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: { ChipIcon(systemName: "ellipsis") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Note menu")
                }
            }
            // New words stay in sight as they land.
            .onChange(of: note?.list.items.count) { old, new in if (new ?? 0) > (old ?? 0) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } } }
            .onChange(of: note?.body) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } }
            .onChange(of: listening) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } }
            }

            BottomFade()
            NoteHeard(on: listening)
            bottomBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model.wantsKeyboard else { return }
            model.wantsKeyboard = false
            typing = true
            // Focus asked for before the page is on screen is dropped.
            try? await Task.sleep(for: .milliseconds(120))
            keyboard = true
        }
        .onChange(of: keyboard) { _, up in
            guard !up else { return }
            // Return lets go of the field for a moment before the next line, so only a keyboard that stays down counts.
            Task {
                try? await Task.sleep(for: .milliseconds(200))
                if !keyboard && draft.isEmpty { withAnimation(.house) { typing = false } }
            }
        }
        .onDisappear { model.dropIfUntouched(noteId) }
        .sheet(isPresented: $showLog) { LogSheet(text: model.logText()) }
        .alert("Delete this note?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { model.delete(noteId); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This cannot be undone.") }
        .onAppear { if let note { model.open(note) } }
        .task { if fresh { try? await Task.sleep(for: .milliseconds(900)); fresh = false } }
        .sensoryFeedback(.success, trigger: model.tick)
        .sensoryFeedback(.warning, trigger: model.warn)
    }

    /// Sort, then Sorting, then Sorted. Tapping again puts the list back in spoken order.
    func sortButton(_ note: Note) -> some View {
        let sorted = note.list.grouped
        return Button {
            guard !sorting else { return }
            if sorted { model.setGrouped(noteId, false); return }
            sorting = true
            Task {
                try? await Task.sleep(for: .milliseconds(650))
                model.setGrouped(noteId, true)
                sorting = false
            }
        } label: {
            HStack(spacing: 5) {
                if sorting { ProgressView().controlSize(.mini).tint(Ink.ink) }
                else { Image(systemName: sorted ? "checkmark" : "arrow.up.arrow.down").font(.system(size: 11, weight: .semibold)) }
                Text(sorting ? "Sorting" : (sorted ? "Sorted" : "Sort")).font(Face.ui(13, .semibold)).contentTransition(.interpolate)
            }
            .foregroundStyle(sorted ? Ink.paper : Ink.ink)
            .padding(.horizontal, 12).frame(height: 30)
            .background(sorted ? Ink.ink : Color.white.opacity(0.55), in: Capsule())
            .overlay(Capsule().stroke(sorted ? Color.clear : Ink.ink.opacity(0.18), lineWidth: 1))
            .animation(.house, value: sorted)
            .animation(.house, value: sorting)
        }
        .buttonStyle(Press())
        .sensoryFeedback(.selection, trigger: sorted)
    }

    /// The small round mic, and beside it what just changed, with Undo. While typing it is the field and its arrow.
    @ViewBuilder var bottomBar: some View {
        if typing {
            HStack(spacing: 10) {
                TextField(note?.isWritten == true ? "Type, then return" : "Type an item, then return", text: $draft)
                    .font(Face.ui(16)).foregroundStyle(Ink.text)
                    .padding(.horizontal, 16).frame(height: 44)
                    .background(Ink.card, in: Capsule())
                    .overlay(Capsule().strokeBorder(Ink.ink, lineWidth: 1.5))
                    .focused($keyboard)
                    .submitLabel(.next)
                    .onSubmit(send)
                Button { if draft.isEmpty { stopTyping() } else { send() } } label: {
                    Image(systemName: draft.isEmpty ? "keyboard.chevron.compact.down" : "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.paper)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44).background(Ink.ink, in: Circle())
                }
                .buttonStyle(Press(scale: 0.9))
                .accessibilityLabel(draft.isEmpty ? "Hide the keyboard" : "Add this line")
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
            .transition(.opacity)
        } else {
            HStack(spacing: 16) {
                ChangePill(noteId: noteId)
                Spacer(minLength: 0)
                TalkButton()
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
            .transition(.opacity)
        }
    }

    func send() { let t = draft; draft = ""; model.typed(t, in: noteId); keyboard = true }

    func startTyping() {
        guard !typing, !listening else { return }
        withAnimation(.house) { typing = true }
        Task { try? await Task.sleep(for: .milliseconds(60)); keyboard = true }
    }
    func stopTyping() { keyboard = false; draft = ""; withAnimation(.house) { typing = false } }

    func subtitle(_ n: Note) -> String {
        let when = n.updatedAt.shortWhen + ", " + n.updatedAt.formatted(date: .omitted, time: .shortened)
        if n.kind == "poem" { let c = n.poemLines.filter { !$0.isEmpty }.count; return when + (c == 0 ? " · empty" : " · \(c) line\(c == 1 ? "" : "s")") }
        if n.kind == "text" { return when + (n.words == 0 ? " · empty" : " · \(n.words) word\(n.words == 1 ? "" : "s")") }
        if n.list.items.isEmpty { return when + " · empty" }
        return when + " · \(n.list.items.count) item\(n.list.items.count == 1 ? "" : "s"), \(n.done) done"
    }

    struct Bucket { let title: String; let items: [Item] }

    /// Spoken order unless sorted. Anything the sorter cannot place goes under "Others".
    func groups(_ list: ListState) -> [Bucket] {
        guard list.grouped else { return [Bucket(title: "", items: list.items)] }
        var map: [String: [Item]] = [:]
        for i in list.items { map[i.section ?? Sections.sectionFor(i.name), default: []].append(i) }
        return Sections.order.filter { map[$0] != nil }.map { Bucket(title: $0 == "Other" ? "Others" : $0, items: map[$0] ?? []) }
    }
}

/// What just changed, in a glass pill, with Undo. It also says when something was not understood, and then goes away.
struct ChangePill: View {
    @Environment(AppModel.self) private var model
    let noteId: String

    var problem: String? { if case .error(let e) = model.phase { return e }; return nil }
    var busy: Bool { model.phase == .transcribing || model.phase == .thinking }
    var text: String {
        if let problem { return problem }
        if model.phase == .listening { return "" }
        if busy { return "Writing" }
        if !model.change.isEmpty { return model.change }
        if !model.lastNote.isEmpty { return model.lastNote }
        return model.transcript.isEmpty ? "" : "“\(model.transcript)”"
    }
    var canUndo: Bool { problem == nil && !busy && !model.change.isEmpty }

    var body: some View {
        ZStack {
            if !text.isEmpty {
                HStack(spacing: 8) {
                    Text(text).font(Face.ui(14)).foregroundStyle(Ink.soft).lineLimit(1).contentTransition(.opacity)
                    Spacer(minLength: 0)
                    if canUndo {
                        Button { withAnimation(.house) { model.undoLast(noteId) } } label: {
                            Text("Undo").font(Face.ui(14, .semibold)).foregroundStyle(Ink.ink)
                                .padding(.horizontal, 14).frame(height: 32)
                                .overlay(Capsule().strokeBorder(Ink.ink.opacity(0.18), lineWidth: 1))
                                .contentShape(Rectangle().inset(by: -6))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.leading, 16).padding(.trailing, canUndo ? 6 : 16)
                .frame(height: 44)
                .glassEffect(.regular, in: .capsule)
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .animation(.house, value: text)
        // A change stays while it can be undone. Anything else is seen, then out of the way.
        .task(id: "\(model.transcript)\(model.phase)\(model.change)") {
            guard model.phase == .idle, model.change.isEmpty else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, model.phase == .idle, model.change.isEmpty { withAnimation(.house) { model.transcript = ""; model.lastNote = "" } }
        }
    }
}

/// Talking inside a note: white comes up from the bottom, with the words large on it.
struct NoteHeard: View {
    @Environment(AppModel.self) private var model
    let on: Bool
    var body: some View {
        let words = on ? model.liveTranscript.split(separator: " ").map(String.init) : []
        let from = max(0, words.count - 30)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(Ink.live).frame(width: 8, height: 8)
                Text("Listening").font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            WordFlow(gap: 7, line: 33) {
                ForEach(from..<words.count, id: \.self) { i in
                    Text(words[i]).font(Face.serif(27)).foregroundStyle(Ink.text).tracking(-0.2).transition(.blurReplace)
                }
            }
            .frame(minHeight: 33, alignment: .topLeading)
            .animation(.easeOut(duration: 0.26), value: words.count)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, 70).padding(.bottom, 106)
        .background {
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.95), location: 0.32), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .opacity(on ? 1 : 0)
        .offset(y: on ? 0 : 24)
        .animation(.easeOut(duration: 0.28), value: on)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(!on)
    }
}

/// On the list screens: what was heard and what came of it, for a few seconds.
struct TranscriptStrip: View {
    @Environment(AppModel.self) private var model
    let noteId: String

    var listening: Bool { model.phase == .listening }
    /// In a note the live words show in the note itself, so the strip only speaks up afterwards.
    var visible: Bool { ((model.phase == .transcribing || model.phase == .thinking) && model.compose == .idle && !noteId.isEmpty) || (!listening && !model.transcript.isEmpty) || isError }
    var isError: Bool { if case .error = model.phase { return true }; return false }

    var body: some View {
        if visible {
            HStack(alignment: .top, spacing: 10) {
                if listening { Circle().fill(Ink.live).frame(width: 7, height: 7).padding(.top, 6) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(line).font(Face.serif(16)).foregroundStyle(Ink.text).lineLimit(3)
                    if !meta.isEmpty { Text(meta).font(Face.ui(11.5)).foregroundStyle(Ink.soft).monospacedDigit().lineLimit(2) }
                }
                Spacer(minLength: 0)
                if model.phase == .idle, !model.transcript.isEmpty, !noteId.isEmpty, model.lastTiming != nil {
                    Button { model.undoLast(noteId) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold))
                            Text("Undo").font(Face.ui(13, .semibold))
                        }
                        .foregroundStyle(Ink.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(listening ? Ink.live.opacity(0.09) : Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(listening ? Ink.live.opacity(0.25) : Color.white.opacity(0.7), lineWidth: 1))
            .transition(.opacity.combined(with: .offset(y: 8)))
            // Seen, then out of the way.
            .task(id: "\(model.transcript)\(model.phase)") {
                guard model.phase == .idle else { return }
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled, model.phase == .idle { withAnimation(.house) { model.transcript = ""; model.lastNote = "" } }
            }
        }
    }

    var line: String {
        switch model.phase {
        case .listening: return model.liveTranscript.isEmpty ? "Listening" : "“\(model.liveTranscript)”"
        case .transcribing: return "Hearing"
        case .thinking: return "Writing"
        case .error(let e): return e
        default: return "“\(model.transcript)”"
        }
    }

    var meta: String {
        if isError { return model.modelStatus }
        if !model.lastNote.isEmpty { return model.lastNote }
        return ""
    }
}

/// The mic inside a note: the same round button, in the same place, as New note on the list screens.
/// Tap to talk and tap to stop, or hold while talking.
struct TalkButton: View {
    @Environment(AppModel.self) private var model
    var before: () -> Void = {}
    var listening: Bool { model.phase == .listening }
    var busy: Bool { model.phase == .transcribing || model.phase == .thinking }

    var body: some View {
        MicKey(face: listening ? .stop : .mic,
               label: listening ? "Stop" : busy ? "One moment" : "Keep talking",
               tap: { before(); model.micTap() },
               hold: { before(); if !listening { model.micTap() } },
               letGo: { model.listenWhenReady = false; model.stopListening() })
            .sensoryFeedback(.impact(weight: .light), trigger: listening) { _, on in !on }
            .opacity(busy ? 0.55 : 1)
            .allowsHitTesting(!busy)
    }
}

/// A line rising into place, one after another, when a new note first shows.
struct SettleIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var calm
    let order: Int
    let on: Bool
    @State private var there = false
    func body(content: Content) -> some View {
        content
            .opacity(!on || there ? 1 : 0)
            .offset(y: !on || there || calm ? 0 : 18)
            .onAppear {
                guard on, !there else { return }
                withAnimation(.timingCurve(0.22, 0.9, 0.24, 1, duration: 0.4).delay(0.05 * Double(min(order, 3) + 1))) { there = true }
            }
    }
}

struct LogSheet: View {
    let text: String
    var body: some View {
        NavigationStack {
            ScrollView { Text(text.isEmpty ? "No sessions logged yet." : text).font(.caption.monospaced()).padding() }
                .navigationTitle("Session log")
                .toolbar { if !text.isEmpty { ShareLink(item: text) } }
        }
    }
}
