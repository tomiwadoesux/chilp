import SwiftUI
import ChilpCore

struct NoteView: View {
    @Environment(AppModel.self) private var model
    let noteId: String
    var autoTalk = false
    @State private var showLog = false

    var note: Note? { model.notes.first { $0.id == noteId } }

    var body: some View {
        ScrollView {
            if let note {
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title).font(.system(size: 30, weight: .bold, design: .serif)).padding(.top, 8)
                    Text(subtitle(note)).font(.footnote).foregroundStyle(Ink.soft).padding(.bottom, 10)
                    if note.list.items.isEmpty {
                        Text("Hold the button and say what you need.\n“milk, eggs, bananas and bread”")
                            .font(.system(.body, design: .serif)).foregroundStyle(Ink.soft).padding(.top, 30)
                    }
                    ForEach(groups(note.list), id: \.title) { g in
                        if !g.title.isEmpty {
                            Text(g.title.uppercased()).font(.caption2).tracking(1.2).foregroundStyle(Ink.soft).padding(.top, 14).padding(.bottom, 2)
                        }
                        ForEach(g.items) { item in
                            HStack(spacing: 12) {
                                Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                                    .font(.title3).foregroundStyle(Ink.ink)
                                Text(item.name)
                                    .font(.system(size: 19, design: .serif))
                                    .strikethrough(item.checked)
                                    .foregroundStyle(item.checked ? Ink.soft : Ink.ink)
                                Spacer()
                                if let q = item.qty { Text(q).font(.footnote).foregroundStyle(Ink.soft).monospacedDigit() }
                            }
                            .frame(minHeight: 44)
                            .contentTransition(.numericText())
                            Divider()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 180)
                .animation(.snappy, value: note.list)
            }
        }
        .background(Ink.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }.accessibilityLabel("Undo")
                Menu {
                    Button("Share session log") { showLog = true }
                    Button("Clear this list", role: .destructive) { model.clearOpen() }
                } label: { Image(systemName: "ellipsis") }
            }
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .sheet(isPresented: $showLog) { LogSheet(text: model.logText()) }
        .onAppear { model.open(note ?? model.notes[0]) }
        .sensoryFeedback(.success, trigger: model.tick)
        .sensoryFeedback(.warning, trigger: model.warn)
    }

    var bottomBar: some View {
        VStack(spacing: 10) {
            TranscriptStrip()
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button { } label: {
                        Text("aa").font(.body.weight(.semibold)).frame(width: 50, height: 50)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Type instead")
                    .disabled(true)

                    TalkButton()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    func undo() {
        guard let note, let idx = model.notes.firstIndex(where: { $0.id == note.id }) else { return }
        let r = Ops.apply([.undo], to: note.list, history: [])
        if r.applied.isEmpty { model.warn += 1 } else { model.notes[idx].list = r.state; model.tick += 1 }
    }

    func subtitle(_ n: Note) -> String {
        let done = n.list.items.filter { $0.checked }.count
        return "\(n.updatedAt.formatted(date: .omitted, time: .shortened)) · \(n.list.items.count) items, \(done) done"
    }

    struct Bucket { let title: String; let items: [Item] }

    func groups(_ list: ListState) -> [Bucket] {
        guard list.grouped else { return [Bucket(title: "", items: list.items)] }
        var map: [String: [Item]] = [:]
        for i in list.items { map[i.section ?? "Other", default: []].append(i) }
        return Sections.order.filter { map[$0] != nil }.map { Bucket(title: $0, items: map[$0]!) }
    }
}

struct TranscriptStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(line).font(.subheadline).foregroundStyle(Ink.ink).lineLimit(3)
            Text(meta).font(.caption).foregroundStyle(Ink.soft).monospacedDigit().lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassEffect(.regular, in: .rect(cornerRadius: 18))
    }

    var line: String {
        switch model.phase {
        case .listening: return model.liveTranscript.isEmpty ? "listening…" : "“\(model.liveTranscript)”"
        case .transcribing: return "hearing…"
        case .thinking: return "editing…"
        default: return model.transcript.isEmpty ? " " : "“\(model.transcript)”"
        }
    }

    var meta: String {
        if case .error(let e) = model.phase { return e }
        if !model.lastNote.isEmpty { return model.lastNote }
        guard let t = model.lastTiming else { return model.modelStatus }
        var parts = ["\(t.totalMs) ms total", t.source.rawValue]
        if let s = t.sttMs { parts.append("stt \(s)") }
        if let m = t.modelMs { parts.append("model \(m)") }
        return parts.joined(separator: " · ") + "   · \(model.turns) turns"
    }
}

struct TalkButton: View {
    @Environment(AppModel.self) private var model
    @State private var pressing = false

    var listening: Bool { model.phase == .listening }
    var enabled: Bool { model.phase == .idle || listening }

    var body: some View {
        HStack(spacing: 10) {
            if listening { LevelBars() }
            Image(systemName: listening ? "waveform" : "mic.fill").font(.title3)
            Text(label).font(.body.weight(.semibold))
        }
        .foregroundStyle(Ink.paper)
        .frame(maxWidth: .infinity).frame(height: 64)
        .glassEffect(.regular.tint(listening ? Ink.live : Ink.ink).interactive(), in: .capsule)
        .scaleEffect(pressing ? 0.98 : 1)
        .animation(.snappy(duration: 0.2), value: listening)
        .opacity(enabled ? 1 : 0.55)
        .onLongPressGesture(minimumDuration: 0, maximumDistance: 60, perform: {}, onPressingChanged: { down in
            pressing = down
            if down { model.pressDown() } else { model.pressUp() }
        })
        .accessibilityLabel(label)
    }

    var label: String {
        switch model.phase {
        case .idle: return "Hold to talk"
        case .listening: return "Release when done"
        case .booting: return "Getting ready"
        default: return "…"
        }
    }
}

struct LevelBars: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5) { i in
                Capsule().fill(Ink.paper).frame(width: 4, height: on ? 22 : 8)
                    .animation(.easeInOut(duration: 0.45).repeatForever().delay(Double(i) * 0.07), value: on)
            }
        }
        .onAppear { on = true }
    }
}

struct LogSheet: View {
    let text: String
    var body: some View {
        NavigationStack {
            ScrollView { Text(text.isEmpty ? "No sessions logged yet." : text).font(.caption.monospaced()).padding() }
                .navigationTitle("sessions.jsonl")
                .toolbar { if !text.isEmpty { ShareLink(item: text) } }
        }
    }
}
