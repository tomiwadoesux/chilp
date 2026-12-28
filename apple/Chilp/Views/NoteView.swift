import SwiftUI
import ChilpCore

/// One note. The list sits straight on the paper, in the order it was spoken.
struct NoteView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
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

    var body: some View {
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            ScrollViewReader { reader in
            ScrollView {
                if let note {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(note.title).font(Face.serif(32, bold: true)).foregroundStyle(Ink.text)
                        HStack(alignment: .center) {
                            Text(subtitle(note)).font(Face.ui(13)).foregroundStyle(Ink.soft)
                            Spacer()
                            if !note.list.items.isEmpty && !note.isWritten { sortButton(note) }
                        }
                        .padding(.top, 2).padding(.bottom, 12)

                        // Plain text: paragraphs in Newsreader. A poem: its own lines, in italic, with a gap between verses.
                        if note.kind == "text" {
                            ForEach(Array(note.paragraphs.enumerated()), id: \.offset) { _, p in
                                Text(p).font(Face.serif(19)).lineSpacing(6).foregroundStyle(Ink.text).padding(.bottom, 18)
                                    .transition(.blurReplace)
                            }
                        } else if note.kind == "poem" {
                            ForEach(Array(note.poemLines.enumerated()), id: \.offset) { _, l in
                                if l.isEmpty { Color.clear.frame(height: 22) }
                                else { Text(l).font(Face.italic(19)).foregroundStyle(Ink.text).frame(minHeight: 31, alignment: .leading).transition(.blurReplace) }
                            }
                        }

                        if note.list.items.isEmpty && note.body.isEmpty && model.phase != .listening && !typing {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tap the mic and say it.").font(Face.serif(22)).foregroundStyle(Ink.text)
                                Text("A list, a line, a whole poem.").font(Face.ui(15)).foregroundStyle(Ink.soft)
                            }
                            .padding(.top, 40)
                        }

                        ForEach(note.isWritten ? [] : groups(note.list), id: \.title) { g in
                            if !g.title.isEmpty {
                                Text(g.title).font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.top, 14).padding(.bottom, 2)
                            }
                            ForEach(Array(g.items.enumerated()), id: \.element.id) { i, item in
                                HStack(spacing: 12) {
                                    Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 21, weight: .light)).foregroundStyle(item.checked ? Ink.soft : Ink.ink)
                                        .contentTransition(.symbolEffect(.replace))
                                        .symbolEffect(.bounce, value: item.checked)
                                    Text(item.name)
                                        .font(Face.serif(19))
                                        .strikethrough(item.checked)
                                        .foregroundStyle(item.checked ? Ink.soft : Ink.text)
                                    Spacer()
                                    if let q = item.qty, !q.isEmpty { Text(q).font(Face.ui(13)).foregroundStyle(Ink.soft).monospacedDigit() }
                                }
                                .frame(minHeight: 46)
                                .contentShape(Rectangle())
                                .onTapGesture { model.toggleItem(noteId, item.id) }
                                .modifier(SettleIn(order: i, on: fresh))
                                .transition(.blurReplace.combined(with: .offset(y: 6)))
                                if i < g.items.count - 1 { Rectangle().fill(Ink.rule).frame(height: 1) }
                            }
                        }
                        if model.phase == .listening {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Circle().fill(Ink.live).frame(width: 7, height: 7)
                                Text(model.liveTranscript.isEmpty ? "Listening" : model.liveTranscript)
                                    .font(note.kind == "poem" ? Face.italic(19) : Face.serif(19)).foregroundStyle(Ink.soft)
                                    .contentTransition(.interpolate)
                            }
                            .frame(minHeight: 46, alignment: .leading)
                            .padding(.top, 4)
                            .animation(.house, value: model.liveTranscript)
                        }
                        if typing {
                            TextField(note.isWritten ? "Type, then return" : "Type an item, then return", text: $draft)
                                .font(Face.ui(17)).foregroundStyle(Ink.text)
                                .padding(.horizontal, 16).frame(height: 50)
                                .background(Ink.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Ink.ink, lineWidth: 1.5))
                                .focused($keyboard)
                                .submitLabel(.next)
                                .onSubmit { let t = draft; draft = ""; model.typed(t, in: noteId); keyboard = true }
                                .padding(.top, 14)
                                .transition(.opacity)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 58)
                    .padding(.bottom, typing ? 90 : 170)
                    .animation(.house, value: note.list)
                    .animation(.house, value: note.body)
                    Color.clear.frame(height: 1).id("end")
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // New words stay in sight as they land.
            .onChange(of: note?.list.items.count) { old, new in if (new ?? 0) > (old ?? 0) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } } }
            .onChange(of: note?.body) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } }
            .onChange(of: model.phase == .listening) { withAnimation(.house) { reader.scrollTo("end", anchor: .bottom) } }
            }

            BottomFade().frame(height: typing ? 110 : 158).ignoresSafeArea(edges: .bottom)
            bottomBar
        }
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { ChipIcon(systemName: "chevron.left") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back")
                Spacer()
                Menu {
                    Button(note?.pinned == true ? "Unpin note" : "Pin note", systemImage: "pin") { model.togglePin(noteId) }
                    if let note { ShareLink(item: plainText(note)) { Label("Share", systemImage: "square.and.arrow.up") } }
                    Button("Copy as text", systemImage: "doc.on.doc") { if let note { UIPasteboard.general.string = plainText(note) } }
                    Button("Session log", systemImage: "list.bullet.rectangle") { showLog = true }
                    Button("Delete note", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: { ChipIcon(systemName: "ellipsis") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Note menu")
            }
            .padding(.horizontal, 16).padding(.top, 4)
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

    var bottomBar: some View {
        VStack(spacing: 10) {
            TranscriptStrip(noteId: noteId)
                .animation(.house, value: model.phase)
                .animation(.house, value: model.transcript)
            HStack {
                Button { if typing { stopTyping() } else { startTyping() } } label: {
                    Image(systemName: typing ? "keyboard.chevron.compact.down" : "pencil").font(.system(size: 17, weight: .medium)).foregroundStyle(Ink.ink)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44).glassEffect(.regular, in: .circle)
                        .contentShape(Circle())
                }
                .buttonStyle(Press(scale: 0.9))
                .accessibilityLabel(typing ? "Hide the keyboard" : "Type instead")
                Spacer()
                TalkButton { if typing { stopTyping() } }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    func startTyping() {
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

    func plainText(_ n: Note) -> String { n.plainText }

    struct Bucket { let title: String; let items: [Item] }

    /// Spoken order unless sorted. Anything the sorter cannot place goes under "Others".
    func groups(_ list: ListState) -> [Bucket] {
        guard list.grouped else { return [Bucket(title: "", items: list.items)] }
        var map: [String: [Item]] = [:]
        for i in list.items { map[i.section ?? Sections.sectionFor(i.name), default: []].append(i) }
        return Sections.order.filter { map[$0] != nil }.map { Bucket(title: $0 == "Other" ? "Others" : $0, items: map[$0] ?? []) }
    }
}

/// What was heard, plus Undo. While listening it turns red with a small landing dot.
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
