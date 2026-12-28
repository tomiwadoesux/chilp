import SwiftUI
import ChilpCore

enum Route: Hashable {
    case note(String)
    case folder(String)
    case folders
    case recent
    case search
}

/// Home: Pinned, Recent, Folders, with the search field and talk button floating below.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showSettings = false
    @Namespace private var zoom

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.path) {
            ComposeHost(active: model.path.isEmpty) {
            ZStack(alignment: .bottom) {
                Ink.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !model.pinned.isEmpty {
                            SectionHeading(icon: "pin", text: "Pinned").frame(minHeight: 36).padding(.horizontal, 20).riseIn(0)
                            PinnedRows(notes: model.pinned).padding(.horizontal, 20).riseIn(0)
                        }
                        HStack {
                            SectionHeading(icon: "clock", text: "Recent notes")
                            Spacer()
                            NavigationLink(value: Route.recent) { SeeAll() }.buttonStyle(Press())
                        }
                        .frame(minHeight: 36).padding(.leading, 20).padding(.trailing, 14).padding(.top, 14)
                        .riseIn(1)
                        if model.recent.isEmpty {
                            Text("Nothing yet. Tap New note and say it.")
                                .font(Face.ui(14)).foregroundStyle(Ink.soft).padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading).frost(20)
                                .padding(.horizontal, 16)
                        } else {
                            NotePages(notes: Array(model.recent.prefix(6))).riseIn(1)
                        }
                        HStack {
                            SectionHeading(icon: "stack", text: "Stacks (\(model.folders.count))")
                            Spacer()
                            NavigationLink(value: Route.folders) { SeeAll() }.buttonStyle(Press())
                        }
                        .frame(minHeight: 36).padding(.leading, 20).padding(.trailing, 14).padding(.top, 4)
                        SmallFolders(folders: Array(model.folders.prefix(5)), zoom: zoom).padding(.horizontal, 16).padding(.top, 6).riseIn(2)
                    }
                    .padding(.top, 52)
                    .padding(.bottom, 150)
                }
                .scrollIndicators(.hidden)

                BottomFade().frame(height: 158).background(alignment: .bottom) { Ink.paper.frame(height: 80).offset(y: 80) }.allowsHitTesting(false)
                BottomBar()
            }
            .overlay(alignment: .top) {
                TopBar {
                    Button { showSettings = true } label: { ChipIcon(systemName: "gearshape") }
                        .buttonStyle(Press(scale: 0.9))
                        .accessibilityLabel("Settings")
                } trailing: {
                    EditChip()
                    Button { model.showNewFolder = true } label: { ChipIcon(systemName: "stack.plus") }
                        .buttonStyle(Press(scale: 0.9))
                        .accessibilityLabel("New stack")
                }
            }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .note(let id): NoteView(noteId: id, fresh: model.freshId == id)
                case .folder(let name): FolderView(name: name).navigationTransition(.zoom(sourceID: name, in: zoom))
                case .folders: AllFoldersView()
                case .recent: RecentView()
                case .search: SearchView()
                }
            }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
            .sheet(isPresented: $model.showNewFolder) { NewFolderSheet() }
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

/// Pinned notes, one plain line each: the title, and the day it last changed.
/// In edit mode a tap selects the line, and a selected line inverts.
struct PinnedRows: View {
    @Environment(AppModel.self) private var model
    let notes: [Note]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { i, n in
                let on = model.editing && model.selected.contains(n.id)
                Button {
                    if model.editing { model.toggleSelected(n.id) } else { model.path.append(.note(n.id)) }
                } label: {
                    HStack(spacing: 16) {
                        Text(n.title).font(Face.ui(16, .medium)).foregroundStyle(on ? Ink.paper : Ink.text).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(on ? Ink.paper.opacity(0.75) : Ink.soft)
                        if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Ink.paper) }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress(on: on))
                .accessibilityAddTraits(on ? .isSelected : [])
                if i < notes.count - 1 { Rectangle().fill(Ink.line).frame(height: 1) }
            }
        }
        .sensoryFeedback(.selection, trigger: model.selected)
    }
}

/// Recent notes as small pages in a row to swipe through, newest first. The row runs to both edges of the screen, and
/// comes to rest with a page on the left margin.
struct NotePages: View {
    let notes: [Note]
    @State private var at = ScrollPosition(edge: .leading)

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(notes) { NotePage(note: $0).transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top))) }
            }
            .scrollTargetLayout()
            .padding(.top, 2).padding(.bottom, 14)
            .animation(.house, value: notes.map(\.id))
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollPosition($at)
        // A new note goes first, so the row goes back to its start to show it.
        .onChange(of: notes.first?.id) { withAnimation(.house) { at.scrollTo(edge: .leading) } }
    }
}

/// One page: the title, then the first lines as they are in the note, fading out at the foot. The day is written under it.
/// In edit mode a tap selects the page, and a selected page inverts. The writing does not grow with the phone's text size.
struct NotePage: View {
    @Environment(AppModel.self) private var model
    let note: Note

    var on: Bool { model.editing && model.selected.contains(note.id) }
    var ink: Color { on ? Ink.paper : Ink.page }

    var body: some View {
        Button {
            if model.editing { model.toggleSelected(note.id) } else { model.path.append(.note(note.id)) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(note.title).font(.custom("Newsreader-SemiBold", fixedSize: 15)).foregroundStyle(on ? Ink.paper : Ink.text).lineLimit(2)
                    writing
                }
                .padding(.horizontal, 11).padding(.top, 12)
                .frame(width: 128, height: 152, alignment: .topLeading)
                .background(on ? Ink.ink : Ink.card)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(on ? Ink.ink : Ink.rule, lineWidth: 1))
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.84), .init(color: .black.opacity(on ? 1 : 0.45), location: 1)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Ink.ink.opacity(0.05), radius: 1, y: 1)
                .shadow(color: Ink.ink.opacity(0.06), radius: 8, y: 6)
                HStack(spacing: 5) {
                    Text(note.updatedAt.shortWhen).font(Face.ui(12)).foregroundStyle(Ink.soft)
                    if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Ink.ink) }
                }
                .frame(height: 16).padding(.leading, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.95))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(note.title), \(note.updatedAt.shortWhen)")
    }

    @ViewBuilder var writing: some View {
        if note.kind == "poem" {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(note.poemLines.prefix(9).enumerated()), id: \.offset) { _, l in
                    Text(l.isEmpty ? " " : l).font(.custom("Newsreader-Italic", fixedSize: 10.5)).foregroundStyle(ink).frame(minHeight: 14, alignment: .leading)
                }
            }
        } else if note.kind == "text" {
            Text(note.paragraphs.isEmpty ? "Empty" : note.paragraphs.joined(separator: "\n\n")).font(.custom("Newsreader-Regular", fixedSize: 10.5)).lineSpacing(1.5).foregroundStyle(ink)
        } else if note.list.items.isEmpty {
            Text("Empty").font(.custom("Newsreader-Regular", fixedSize: 10.5)).foregroundStyle(ink)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(note.list.items.prefix(7)) { item in
                    HStack(spacing: 5) {
                        Circle().strokeBorder(on ? Ink.paper : Ink.ink, lineWidth: 1).background(Circle().fill(item.checked ? (on ? Ink.paper : Ink.ink) : .clear)).frame(width: 7, height: 7)
                        Text(item.name).font(.custom("Newsreader-Regular", fixedSize: 10.5)).strikethrough(item.checked).foregroundStyle(item.checked && !on ? Ink.soft : ink).lineLimit(1)
                    }
                    .frame(height: 14)
                }
            }
        }
    }
}

/// Folders three to a row, on Home and in Edit folders. The first column's band starts on the page's left margin,
/// the third one's ends on the right margin, and the middle one is centred. In edit mode a tap selects.
struct SmallFolders: View {
    @Environment(AppModel.self) private var model
    let folders: [(name: String, count: Int)]
    var editing = false
    var zoom: Namespace.ID? = nil

    var body: some View {
        // The drawing, the name and, on Home, the day it last changed, then the gap to the next row.
        let row: CGFloat = editing ? 148 + 20 : 165 + 18
        GeometryReader { g in
            let x: [CGFloat] = [-20, (g.size.width - 132) / 2, g.size.width - 112]
            ZStack(alignment: .topLeading) {
                ForEach(Array(folders.enumerated()), id: \.element.name) { i, f in
                    place(f).offset(x: x[i % 3], y: CGFloat(i / 3) * row)
                }
            }
        }
        .frame(height: CGFloat((folders.count + 2) / 3) * row)
    }

    @ViewBuilder func place(_ f: (name: String, count: Int)) -> some View {
        let button = Button { if editing { model.toggleFolder(f.name) } else { model.path.append(.folder(f.name)) } } label: { tile(f.name, f.count) }
            .buttonStyle(Press(scale: 0.95))
        if let zoom { button.matchedTransitionSource(id: f.name, in: zoom) } else { button }
    }

    func tile(_ name: String, _ count: Int) -> some View {
        let front = model.notesIn(name).first
        let on = editing && model.selectedFolders.contains(name)
        return VStack(spacing: 0) {
            SmallStack(title: front?.title ?? "", lines: front?.lines ?? [], count: count, band: model.bandOf(name), selected: on)
            Text(name).font(Face.ui(15, .semibold)).foregroundStyle(Ink.text).lineLimit(1).frame(maxWidth: 116).frame(height: 18).padding(.top, 3)
            if !editing {
                Text(model.lastChanged(name)?.shortWhen ?? "Empty").font(Face.ui(13)).foregroundStyle(Ink.soft).frame(height: 16).padding(.top, 1)
            }
        }
        .frame(width: 132)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(count) notes")
        .accessibilityAddTraits(on ? .isSelected : [])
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
            Text(name).font(Face.ui(15, .semibold)).foregroundStyle(Ink.text).lineLimit(1)
        }
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.3), value: configuration.isPressed)
        .sensoryFeedback(.selection, trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// The two top corners of every screen, in Liquid Glass.
struct TopBar<L: View, T: View>: View {
    @ViewBuilder var leading: L
    @ViewBuilder var trailing: T
    var body: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                leading
                Spacer()
                trailing
            }
        }
        .padding(.horizontal, 16).padding(.top, 4)
    }
}

/// Back is a round glass button with only the arrow.
struct BackChip: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: { ChipIcon(systemName: "chevron.left") }
            .buttonStyle(Press(scale: 0.9))
            .accessibilityLabel("Back")
    }
}

/// Select all, on the left while editing folders.
struct SelectAllChip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let names = Set(model.folders.map { $0.name })
        let all = !names.isEmpty && model.selectedFolders == names
        Button { withAnimation(.house) { model.selectedFolders = all ? [] : names } } label: { ChipText(text: all ? "Select none" : "Select all") }
            .buttonStyle(Press())
            .sensoryFeedback(.selection, trigger: model.selectedFolders)
    }
}

/// Edit, or Done while editing.
struct EditChip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button {
            withAnimation(.house) { model.editing.toggle(); model.selected = []; model.selectedFolders = [] }
        } label: { ChipText(text: model.editing ? "Done" : "Edit", filled: model.editing) }
            .buttonStyle(Press())
            .sensoryFeedback(.selection, trigger: model.editing)
    }
}

/// The upright switch between list view and box view.
struct ViewSwitch: View {
    @Binding var grid: Bool
    var body: some View {
        VStack(spacing: 0) {
            seg("list.bullet", on: !grid, label: "List view") { grid = false }
            seg("square.grid.2x2", on: grid, label: "Box view") { grid = true }
        }
        .padding(.vertical, 2)
        .frame(width: 36)
        .glassEffect(.regular, in: .capsule)
        .sensoryFeedback(.selection, trigger: grid)
    }

    func seg(_ icon: String, on: Bool, label: String, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.house) { action() } } label: {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(on ? Ink.paper : Ink.ink)
                .frame(width: 28, height: 28)
                .background(on ? Ink.ink : Color.clear, in: Circle())
                .frame(width: 44, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.9))
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Large Newsreader title in cool black with a grey line under it.
struct PageTitle: View {
    let title: String
    let sub: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Face.serif(34, bold: true)).foregroundStyle(Ink.text).lineLimit(1)
            Text(sub).font(Face.ui(15)).foregroundStyle(Ink.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.bottom, 20)
    }
}

/// Search field and talk button in Liquid Glass, the same on every list screen.
/// Hold the button anywhere: "open lists", "new folder recipes", or just start a list.
/// In edit mode the bar becomes the delete bar.
struct BottomBar: View {
    @Environment(AppModel.self) private var model
    @State private var pressing = false
    /// On the All folders page the bar acts on folders: Rename and Delete.
    var folders = false
    @State private var confirm = false
    @State private var renaming = false
    @State private var newName = ""

    var listening: Bool { model.phase == .listening }
    var count: Int { folders ? model.selectedFolders.count : model.selected.count }
    var what: String { folders ? "stack" : "note" }

    /// “Dinner for six” and “Sunday”, or the first two and how many more.
    var named: String {
        let names = folders ? model.selectedFolders.sorted() : model.notes.filter { model.selected.contains($0.id) }.map { $0.title }
        let q = names.map { "“\($0)”" }
        return q.count <= 2 ? q.joined(separator: " and ") : q.prefix(2).joined(separator: ", ") + " and \(q.count - 2) more"
    }
    var inside: Int { model.notes.filter { model.selectedFolders.contains($0.folder) }.count }

    var body: some View {
        if model.editing {
            VStack(spacing: 8) {
                Text(count == 0 ? "Tap \(what)s to select them" : "\(count) \(what)\(count == 1 ? "" : "s") selected")
                    .font(Face.ui(13)).foregroundStyle(Ink.soft)
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .background(Ink.paper, in: Capsule())
                HStack(spacing: 0) {
                    if folders {
                        action("pencil", "Rename", Ink.ink, on: count == 1) { newName = model.selectedFolders.first ?? ""; renaming = true }
                    }
                    action("trash", "Delete", Ink.live, on: count > 0) { confirm = true }
                }
                .padding(.horizontal, 6)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
            // Deleting asks once, with the phone's own alert.
            .alert("Delete \(count) \(what)\(count == 1 ? "" : "s")?", isPresented: $confirm) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { withAnimation(.house) { if folders { model.deleteFolders() } else { model.deleteSelected() } } }
            } message: {
                Text(folders ? "\(named) and the \(inside) note\(inside == 1 ? "" : "s") inside will be removed from this phone. You can’t undo this."
                             : "\(named) will be removed from this phone. You can’t undo this.")
            }
            .alert("Rename stack", isPresented: $renaming) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Rename") { if let from = model.selectedFolders.first { withAnimation(.house) { _ = model.renameFolder(from, to: newName) } } }
            }
        } else {
            VStack(spacing: 10) {
                TranscriptStrip(noteId: "").padding(.horizontal, 16)
                bar
            }
        }
    }

    func action(_ icon: String, _ label: String, _ color: Color, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 16, weight: .medium))
                Text(label).font(Face.ui(12, .semibold))
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity).frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(Press(scale: 0.97))
        .disabled(!on)
        .opacity(on ? 1 : 0.4)
    }

    var bar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { model.searchQuery = ""; model.path.append(.search) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                        Text("Search anything").font(Face.ui(16))
                        Spacer()
                    }
                    .foregroundStyle(Ink.soft)
                    .padding(.horizontal, 16).frame(height: 44)
                    .glassEffect(.regular, in: .capsule)
                }
                .buttonStyle(Press(scale: 0.98))

                // The New note button sits here; ComposeHost draws it above everything else.
                Color.clear.frame(width: 56, height: 56)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 10)
        .sensoryFeedback(.success, trigger: model.tick)
        .sensoryFeedback(.warning, trigger: model.warn)
    }
}

/// The frame every list screen shares: paper, scrolling content, the fade, the bottom bar, the top corners.
struct ListScreen<Content: View, T: View>: View {
    @Environment(AppModel.self) private var model
    var top: CGFloat = 64
    /// The All folders page: the bottom bar and "Select all" act on folders.
    var folders = false
    @ViewBuilder var content: Content
    @ViewBuilder var trailing: T

    var body: some View {
        ComposeHost(active: !model.path.isEmpty) {
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            ScrollView {
                content
                    .padding(.top, top).padding(.bottom, 150)
            }
            .scrollIndicators(.hidden)
            BottomFade().frame(height: 158).background(alignment: .bottom) { Ink.paper.frame(height: 80).offset(y: 80) }.allowsHitTesting(false)
            BottomBar(folders: folders)
        }
        .overlay(alignment: .top) {
            TopBar {
                if folders && model.editing { SelectAllChip() } else { BackChip() }
            } trailing: { trailing }
        }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear { model.editing = false; model.selected = []; model.selectedFolders = [] }
    }
}

/// One folder: the stack opening beside its name, then its notes as boxes or as a list.
struct FolderView: View {
    @Environment(AppModel.self) private var model
    let name: String
    @AppStorage("folderAsGrid") private var grid = true

    var body: some View {
        let notes = model.notesIn(name)
        ListScreen(top: 50) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    StackSprite()
                    Rectangle().fill(Ink.rule).frame(width: 1, height: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(Face.serif(30, bold: true)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7)
                        Text(notes.isEmpty ? "No notes yet" : "\(notes.count) note\(notes.count == 1 ? "" : "s") · last changed \(lower(notes[0].updatedAt.shortWhen))")
                            .font(Face.ui(13)).foregroundStyle(Ink.soft)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4).padding(.bottom, 16)
                if notes.isEmpty {
                    Text("Say “new list” to add one here.").font(Face.ui(14)).foregroundStyle(Ink.soft).padding(.top, 16)
                } else {
                    NoteGrid(notes: notes, grid: grid)
                }
            }
            .padding(.horizontal, 16)
        } trailing: {
            EditChip()
            ViewSwitch(grid: $grid)
        }
    }

    func lower(_ s: String) -> String { s == "Today" || s == "Yesterday" ? s.lowercased() : s }
}

/// Every note, newest first, as boxes two to a row or as a list.
struct RecentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("recentAsGrid") private var grid = true

    var body: some View {
        ListScreen {
            VStack(spacing: 0) {
                PageTitle(title: "Recent notes", sub: "Every note, newest first")
                NoteGrid(notes: model.notes.sorted { $0.updatedAt > $1.updatedAt }, grid: grid)
            }
            .padding(.horizontal, 16)
        } trailing: {
            EditChip()
            ViewSwitch(grid: $grid)
        }
    }
}

/// Every folder as a banded stack, two to a row, with its name and the day it last changed.
struct AllFoldersView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let folders = model.folders
        ListScreen(folders: true) {
            VStack(spacing: 0) {
                PageTitle(title: "Stacks", sub: model.editing ? "Tap stacks to select them" : "\(folders.count) stack\(folders.count == 1 ? "" : "s")").padding(.horizontal, 16)
                ZStack(alignment: .top) {
                if model.editing {
                    SmallFolders(folders: folders, editing: true).padding(.horizontal, 16)
                        .transition(.opacity.combined(with: .scale(scale: 1.08, anchor: .top)))
                } else {
                GeometryReader { g in
                    // The band is 112 of the drawing's 160 points wide and starts 24 in. Two stacks are sized
                    // so the left band starts on the left page margin and the right band ends on the right one.
                    let w = g.size.width
                    let u = min(1.5, (w - 40 - 36) / 224)
                    let size = 160 * u
                    let rowH = size + 40 + 18
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(folders.enumerated()), id: \.offset) { i, f in
                            Button { model.path.append(.folder(f.name)) } label: { tile(f.name, f.count, size) }
                                .buttonStyle(Press(scale: 0.97))
                                .offset(x: i % 2 == 0 ? 20 - 24 * u : w - 20 - 136 * u, y: CGFloat(i / 2) * rowH)
                        }
                    }
                }
                .frame(height: gridHeight(folders.count))
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                }
                }
                .animation(.house, value: model.editing)
            }
        } trailing: {
            EditChip()
            if !model.editing {
                Button { model.showNewFolder = true } label: { ChipIcon(systemName: "stack.plus") }
                    .buttonStyle(Press(scale: 0.9))
                    .accessibilityLabel("New stack")
            }
        }
        .sensoryFeedback(.selection, trigger: model.selectedFolders)
    }

    func gridHeight(_ n: Int) -> CGFloat {
        let w = UIScreen.main.bounds.width
        let u = min(1.5, (w - 40 - 36) / 224)
        return CGFloat((n + 1) / 2) * (160 * u + 58)
    }

    func tile(_ name: String, _ count: Int, _ size: CGFloat) -> some View {
        let front = model.notesIn(name).first
        return VStack(spacing: 2) {
            StackView(title: front?.title ?? "", lines: Array((front?.lines ?? []).prefix(8)), count: count, band: model.bandOf(name), size: size)
            VStack(spacing: 1) {
                Text(name).font(Face.ui(16, .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                Text(model.lastChanged(name)?.shortWhen ?? "Empty").font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            .padding(.top, 2)
        }
        .frame(width: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(count) notes")
    }
}

/// Notes as boxes two to a row, or as slim cards one to a row.
struct NoteGrid: View {
    let notes: [Note]
    let grid: Bool
    var body: some View {
        if grid {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(notes) { NoteCard(note: $0) }
            }
        } else {
            VStack(spacing: 8) { ForEach(notes) { NoteRowCard(note: $0) } }
        }
    }
}

/// Opens the note, or selects it in edit mode.
private struct NoteTap<Label: View>: View {
    @Environment(AppModel.self) private var model
    let id: String
    var scale: CGFloat = 0.97
    @ViewBuilder var label: Label
    var body: some View {
        Button {
            if model.editing { model.toggleSelected(id) } else { model.path.append(.note(id)) }
        } label: { label }
            .buttonStyle(Press(scale: scale))
    }
}

private struct Tick: View {
    let done: Bool
    let size: CGFloat
    var on = false
    var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: size, weight: .regular))
            .foregroundStyle(on ? Ink.paper : Ink.ink)
    }
}

/// Box view: purposely tiny text, so the box shows almost the whole note.
struct NoteCard: View {
    @Environment(AppModel.self) private var model
    let note: Note
    var body: some View {
        let on = model.editing && model.selected.contains(note.id)
        let soft = on ? Ink.paper.opacity(0.75) : Ink.soft
        let total = note.list.items.count
        NoteTap(id: note.id) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Cover(on: on)
                    Text(note.folder).font(Face.ui(12, .medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(note.updatedAt.shortWhen).font(Face.ui(12))
                }
                .foregroundStyle(soft)
                .frame(height: 16).padding(.bottom, 12)
                Text(note.title).font(Face.serif(18, bold: true)).foregroundStyle(on ? Ink.paper : Ink.text)
                    .lineLimit(2).multilineTextAlignment(.leading).padding(.bottom, 8)
                VStack(alignment: .leading, spacing: 0) {
                    if note.kind == "text" {
                        Text(note.paragraphs.isEmpty ? "Empty" : note.paragraphs.joined(separator: "\n")).font(Face.serif(10)).lineSpacing(3.5)
                            .foregroundStyle(on ? Ink.paper : Ink.note).lineLimit(11).multilineTextAlignment(.leading)
                    } else if note.kind == "poem" {
                        // A poem keeps its lines, in italic, with a thin rule down the left.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(note.poemLines.filter { !$0.isEmpty }.prefix(10).enumerated()), id: \.offset) { _, l in
                                Text(l).font(Face.italic(10)).lineLimit(1).foregroundStyle(on ? Ink.paper : Ink.note).frame(height: 15)
                            }
                        }
                        .padding(.leading, 9)
                        .overlay(alignment: .leading) { Rectangle().fill(on ? Ink.paper.opacity(0.5) : Ink.rule).frame(width: 1) }
                    } else {
                        ForEach(note.list.items.prefix(10)) { it in
                            HStack(spacing: 6) {
                                Tick(done: it.checked, size: 9, on: on)
                                Text(it.name).font(Face.serif(10)).strikethrough(it.checked).lineLimit(1)
                                    .foregroundStyle(it.checked ? soft : (on ? Ink.paper : Ink.note))
                            }
                            .frame(height: 15)
                        }
                        if total == 0 { Text("Empty").font(Face.serif(10)).foregroundStyle(soft) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                if total > 0 && !note.isWritten {
                    HStack(spacing: 10) {
                        Track(part: Double(note.done) / Double(total))
                        Text("\(note.done) of \(total)").font(Face.ui(11)).monospacedDigit().foregroundStyle(soft)
                    }
                    .frame(height: 14).padding(.top, 12)
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 248)
            .background(on ? Ink.ink : Ink.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(on ? Ink.ink : Ink.cardRule, lineWidth: 1))
            .shadow(color: Ink.ink.opacity(0.06), radius: 12, y: 8)
        }
    }
}

/// List view: title and where the note lives on the first line, its first items on the second.
struct NoteRowCard: View {
    @Environment(AppModel.self) private var model
    let note: Note
    var body: some View {
        let on = model.editing && model.selected.contains(note.id)
        let soft = on ? Ink.paper.opacity(0.75) : Ink.soft
        let fg = on ? Ink.paper : Ink.text
        let total = note.list.items.count
        NoteTap(id: note.id, scale: 0.98) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Cover(on: on)
                    Text(note.title).font(Face.serif(16, bold: true)).foregroundStyle(fg).lineLimit(1)
                    Spacer(minLength: 6)
                    Text("\(note.folder) · \(note.updatedAt.shortWhen)").font(Face.ui(12)).foregroundStyle(soft).lineLimit(1).layoutPriority(1)
                }
                .frame(height: 22)
                HStack(spacing: 10) {
                    // The first items run along one line and fade out where they meet the count.
                    Color.clear.frame(maxWidth: .infinity).frame(height: 20)
                        .overlay(alignment: .leading) {
                            HStack(spacing: 12) {
                                if note.isWritten {
                                    Text(note.preview).font(note.kind == "poem" ? Face.italic(14) : Face.serif(14)).lineLimit(1).foregroundStyle(fg)
                                }
                                ForEach(note.isWritten ? [] : Array(note.list.items.prefix(4))) { it in
                                    HStack(spacing: 6) {
                                        Tick(done: it.checked, size: 11, on: on)
                                        Text(it.name).font(Face.serif(14)).strikethrough(it.checked).lineLimit(1)
                                            .foregroundStyle(it.checked ? soft : fg)
                                    }
                                }
                                if total == 0 && !note.isWritten { Text("Empty").font(Face.serif(14)).foregroundStyle(soft) }
                            }
                            .fixedSize()
                        }
                        .clipped()
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                    if total > 0 && !note.isWritten {
                        Track(part: Double(note.done) / Double(total)).frame(width: 28)
                        Text("\(note.done) of \(total)").font(Face.ui(11)).monospacedDigit().foregroundStyle(soft)
                    }
                }
                .frame(height: 20).padding(.leading, 22)
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(on ? Ink.ink : Ink.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? Ink.ink : Ink.cardRule, lineWidth: 1))
            .shadow(color: Ink.ink.opacity(0.05), radius: 8, y: 6)
        }
    }
}
