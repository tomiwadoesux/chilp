import SwiftUI
import ChilpCore

enum Route: Hashable {
    case note(String)
    case folder(String)
    case recent
    case search
}

/// Home: Pinned, Recent, Folders, with the search field and talk button floating below.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showSettings = false
    @State private var showNewFolder = false
    @Namespace private var zoom

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            ZStack(alignment: .bottom) {
                Ink.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !model.pinned.isEmpty {
                            SectionHeading(icon: "pin", text: "Pinned").padding(.leading, 4).frame(minHeight: 36).riseIn(0)
                            NoteRows(notes: model.pinned).riseIn(0)
                        }
                        HStack {
                            SectionHeading(icon: "clock", text: "Recent")
                            Spacer()
                            NavigationLink(value: Route.recent) { SeeAll() }.buttonStyle(Press())
                        }
                        .padding(.leading, 4).padding(.top, 6).frame(minHeight: 36)
                        .riseIn(1)
                        if model.recent.isEmpty {
                            Text("Nothing yet. Hold the talk button and say it.")
                                .font(Face.ui(14)).foregroundStyle(Ink.soft).padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading).frost(20)
                        } else {
                            NoteRows(notes: Array(model.recent.prefix(6))).riseIn(1)
                        }
                        HStack {
                            SectionHeading(icon: "folder", text: "Folders (\(model.folders.count))")
                            Spacer()
                        }
                        .padding(.leading, 4).padding(.top, 10).frame(minHeight: 36)
                        FolderGrid(folders: Array(model.folders.prefix(5)), zoom: zoom).riseIn(2)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 52)
                    .padding(.bottom, 150)
                }
                .scrollIndicators(.hidden)

                BottomFade().frame(height: 158).ignoresSafeArea(edges: .bottom)
                VStack(spacing: 10) {
                    TranscriptStrip(noteId: "").padding(.horizontal, 16)
                    HomeBar()
                }
            }
            .overlay(alignment: .top) {
                HStack(spacing: 8) {
                    Button { showSettings = true } label: { ChipIcon(systemName: "gearshape") }
                        .buttonStyle(Press())
                        .accessibilityLabel("Settings")
                    Spacer()
                    Button { showNewFolder = true } label: { ChipIcon(systemName: "folder.badge.plus") }
                        .buttonStyle(Press())
                        .accessibilityLabel("New folder")
                }
                .padding(.horizontal, 16).padding(.top, 4)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .note(let id): NoteView(noteId: id)
                case .folder(let name): FolderView(name: name).navigationTransition(.zoom(sourceID: name, in: zoom))
                case .recent: RecentView()
                case .search: SearchView()
                }
            }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
            .sheet(isPresented: $showNewFolder) { NewFolderSheet() }
        }
        .tint(Ink.ink)
    }
}

struct SeeAll: View {
    var body: some View {
        HStack(spacing: 4) {
            Text("See all").font(Face.ui(13, .semibold))
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
        }
        .foregroundStyle(Ink.ink)
        .padding(.horizontal, 6).frame(minHeight: 36)
    }
}

/// A frosted card of slim note rows: title, one-line preview, day, chevron.
struct NoteRows: View {
    let notes: [Note]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { i, n in
                NavigationLink(value: Route.note(n.id)) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(n.title).font(Face.ui(15, .semibold)).foregroundStyle(Ink.ink).lineLimit(1)
                            Text(n.preview).font(Face.ui(13)).foregroundStyle(Ink.soft).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.chevron)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 5)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                if i < notes.count - 1 {
                    Rectangle().fill(Ink.ink.opacity(0.08)).frame(height: 1)
                }
            }
        }
        .frost(20)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Up to five drawn folders: three on the first row, two centred on the second.
struct FolderGrid: View {
    @Environment(AppModel.self) private var model
    let folders: [(name: String, count: Int)]
    let zoom: Namespace.ID

    var body: some View {
        VStack(spacing: 10) {
            // Three spread edge to edge; one or two sit together from the left.
            HStack(spacing: folders.count >= 3 ? 0 : 26) {
                ForEach(Array(folders.prefix(3).enumerated()), id: \.offset) { i, f in
                    tile(f.name, f.count, 96)
                    if folders.count >= 3 && i < 2 { Spacer(minLength: 0) }
                }
                if folders.count < 3 { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 12)
            if folders.count > 3 {
                HStack(spacing: 28) {
                    ForEach(Array(folders.dropFirst(3).prefix(2).enumerated()), id: \.offset) { _, f in
                        tile(f.name, f.count, 100)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    func tile(_ name: String, _ count: Int, _ size: CGFloat) -> some View {
        NavigationLink(value: Route.folder(name)) { EmptyView() }
            .buttonStyle(FolderTile(name: name, count: count, size: size,
                                    cards: model.notesIn(name).prefix(3).map { (title: $0.title, snippet: $0.preview) }))
            .matchedTransitionSource(id: name, in: zoom)
    }
}

/// The folder opens under the finger and settles when let go.
struct FolderTile: ButtonStyle {
    let name: String
    let count: Int
    let size: CGFloat
    let cards: [(title: String, snippet: String)]

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            FolderGlyph(cards: cards, count: count, size: size, open: configuration.isPressed)
            Text(name).font(Face.ui(15, .semibold)).foregroundStyle(Ink.ink).lineLimit(1)
        }
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.3), value: configuration.isPressed)
        .sensoryFeedback(.selection, trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// Search field and talk button. The talk button is the larger of the two.
/// Hold it anywhere on Home: "open lists", "new folder recipes", or just start a list.
struct HomeBar: View {
    @Environment(AppModel.self) private var model
    @State private var pressing = false

    var listening: Bool { model.phase == .listening }

    var body: some View {
        HStack(spacing: 10) {
            Button { model.searchQuery = ""; model.path.append(.search) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                    Text("Search anything").font(Face.ui(16))
                    Spacer()
                }
                .foregroundStyle(Ink.soft)
                .padding(.horizontal, 16).frame(height: 44)
                .frost(22)
            }
            .buttonStyle(Press(scale: 0.98))

            Image(systemName: listening ? "waveform" : "mic.fill").font(.system(size: 21, weight: .medium))
                .foregroundStyle(Ink.paper)
                .frame(width: 56, height: 56)
                .background(listening ? Ink.live : Ink.ink.opacity(0.94), in: Circle())
                .contentTransition(.symbolEffect(.replace))
                .scaleEffect(pressing ? 1.14 : 1)
                .shadow(color: (listening ? Ink.live : Ink.ink).opacity(pressing ? 0.35 : 0.18), radius: pressing ? 16 : 8, y: 4)
                .animation(.spring(duration: 0.3, bounce: 0.35), value: pressing)
                .animation(.spring(duration: 0.3), value: listening)
                .sensoryFeedback(.impact(weight: .medium), trigger: pressing)
                .opacity(model.phase == .idle || listening ? 1 : 0.55)
                .onLongPressGesture(minimumDuration: 0, maximumDistance: 60, perform: {}, onPressingChanged: { down in
                    pressing = down
                    if down { model.pressDown() } else { model.pressUp() }
                })
                .accessibilityLabel("Hold to talk")
        }
        .padding(.horizontal, 16).padding(.bottom, 10)
        .sensoryFeedback(.success, trigger: model.tick)
        .sensoryFeedback(.warning, trigger: model.warn)
    }
}

/// One folder: its drawn cover, then every note inside, newest first.
struct FolderView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let name: String
    @State private var opened = false

    var body: some View {
        let notes = model.notesIn(name)
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 14) {
                        FolderGlyph(cards: notes.prefix(3).map { (title: $0.title, snippet: $0.preview) }, count: notes.count, size: 88, open: opened)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(Face.serif(34, bold: true)).foregroundStyle(Ink.ink).lineLimit(1).minimumScaleFactor(0.7)
                            Text(notes.isEmpty ? "No notes yet" : "\(notes.count) note\(notes.count == 1 ? "" : "s") · last changed \(notes[0].updatedAt.shortWhen.lowercased())")
                                .font(Face.ui(13)).foregroundStyle(Ink.soft)
                        }
                        .padding(.top, 12)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4).padding(.top, 56).padding(.bottom, 18)
                    if notes.isEmpty {
                        Text("Tap the plus to start a list here.").font(Face.ui(14)).foregroundStyle(Ink.soft).padding(.top, 20)
                    } else {
                        NoteRows(notes: notes)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { ChipText(text: "Home", leading: "chevron.left") }.buttonStyle(Press())
                Spacer()
                Button {
                    withAnimation(.house) { _ = model.addNote(in: name) }
                } label: { ChipIcon(systemName: "plus") }
                    .buttonStyle(Press())
                    .accessibilityLabel("New list in this folder")
            }
            .padding(.horizontal, 16).padding(.top, 4)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { opened = true }
    }
}

/// Every note, newest first, as a list or as small boxes two to a row.
struct RecentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("recentAsGrid") private var grid = true

    var all: [Note] { model.notes.sorted { $0.updatedAt > $1.updatedAt } }

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Recent").font(Face.serif(30, bold: true)).foregroundStyle(Ink.ink)
                    Text("Every note, newest first").font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.bottom, 14)
                    if grid {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                            ForEach(all) { n in
                                NavigationLink(value: Route.note(n.id)) { NoteBox(note: n) }.buttonStyle(Press(scale: 0.97))
                            }
                        }
                    } else {
                        NoteRows(notes: all)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 56).padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { ChipText(text: "Home", leading: "chevron.left") }.buttonStyle(Press())
                Spacer()
                VStack(spacing: 0) {
                    viewToggle("list.bullet", on: !grid) { withAnimation(.house) { grid = false } }
                    viewToggle("square.grid.2x2", on: grid) { withAnimation(.house) { grid = true } }
                }
                .frost(14)
            }
            .padding(.horizontal, 16).padding(.top, 4)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: grid)
    }

    func viewToggle(_ icon: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? Ink.paper : Ink.ink)
                .frame(width: 30, height: 24)
                .background(on ? Ink.ink : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .padding(2)
        }
        .buttonStyle(.plain)
    }
}

/// A small box that shows almost the whole note in purposely tiny text.
struct NoteBox: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(note.folder).font(Face.ui(10.5)).foregroundStyle(Ink.soft)
                Spacer()
                Text(note.updatedAt.shortWhen).font(Face.ui(10.5)).foregroundStyle(Ink.soft)
            }
            Text(note.title).font(Face.serif(15, bold: true)).foregroundStyle(Ink.ink).lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(note.list.items.prefix(9)) { it in
                    HStack(spacing: 5) {
                        Image(systemName: it.checked ? "checkmark.circle.fill" : "circle").font(.system(size: 8))
                        Text(it.name).font(Face.ui(10)).strikethrough(it.checked).lineLimit(1)
                    }
                    .foregroundStyle(it.checked ? Ink.soft : Ink.ink)
                }
            }
            Spacer(minLength: 0)
            Text(note.list.items.isEmpty ? "Empty" : "\(note.done) of \(note.list.items.count)")
                .font(Face.ui(10.5)).foregroundStyle(Ink.soft)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Ink.rule, lineWidth: 1))
    }
}
