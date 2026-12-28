import SwiftUI
import ChilpCore

enum Route: Hashable {
    case note(String)
    case folder(String)
    case folders
    case recent
    case search
    case shelves
    case shelf(String)
}

/// Home: Pinned, Recent, Folders, with the search field and talk button floating below.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    /// How far Settings is in, from 0 to 1. It follows the finger.
    @State private var side: CGFloat = 0
    /// A shelf that was just made. Its page opens once the sheet is out of the way.
    @State private var madeShelf: String?
    @Namespace private var zoom

    var body: some View {
        @Bindable var model = model
        ZStack {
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
                            NavigationLink(value: Route.recent) { SeeAll() }.buttonStyle(Press()).accessibilityLabel("See all recent notes")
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
                            NavigationLink(value: Route.folders) { SeeAll() }.buttonStyle(Press()).accessibilityLabel("See all stacks")
                        }
                        .frame(minHeight: 36).padding(.leading, 20).padding(.trailing, 14).padding(.top, 4)
                        SmallFolders(folders: Array(model.folders.prefix(5))).padding(.horizontal, 16).padding(.top, 8).riseIn(2)
                        HomeShelves().padding(.top, 14).riseIn(3)
                    }
                    .padding(.top, 4)
                    .padding(.bottom, 150)
                }
                .scrollIndicators(.hidden)
                .softTop {
                TopBar {
                    Button { withAnimation(.side) { side = 1 } } label: { ChipIcon(systemName: "gearshape") }
                        .buttonStyle(Press(scale: 0.9))
                        .accessibilityLabel("Settings")
                } trailing: {
                    EditChip()
                    Button { model.showNewFolder = true } label: { ChipIcon(systemName: "stack.plus") }
                        .buttonStyle(Press(scale: 0.9))
                        .accessibilityLabel("New stack")
                }
                }

                BottomFade()
                BottomBar()
            }
            }
            .modifier(SettingsSide(p: $side))
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .note(let id):
                    // Opened by a tap, it grows out of its own small page and goes back into it. Pulling it down closes it.
                    if let page = model.grewFrom[id] { NoteView(noteId: id, fresh: model.freshId == id).navigationTransition(.zoom(sourceID: page + id, in: zoom)) }
                    else { NoteView(noteId: id, fresh: model.freshId == id) }
                case .folder(let name): FolderView(name: name)
                case .folders: AllFoldersView()
                case .recent: RecentView()
                case .search: SearchView()
                case .shelves: ShelvesView()
                case .shelf(let name): ShelfView(name: name)
                }
            }
            .sheet(isPresented: $model.showNewFolder) { NewFolderSheet() }
            .sheet(isPresented: $model.showNewShelf, onDismiss: { if let s = madeShelf { madeShelf = nil; model.path.append(.shelf(s)) } }) { NewShelfSheet { madeShelf = $0 } }
            .sheet(item: $model.shelving) { ShelvingSheet(what: $0) }
        }
        .environment(\.zoom, zoom)
        .environment(\.zoomPage, "home:")
        .tint(Ink.ink)
        FlightLayer()
        }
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
/// In edit mode a tap ticks the box in front of it.
struct PinnedRows: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zoomPage) private var page
    let notes: [Note]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(notes.enumerated()), id: \.element.id) { i, n in
                let on = model.editing && model.selected.contains(n.id)
                Button {
                    if model.editing { model.toggleSelected(n.id) } else { model.growNote(n.id, from: page) }
                } label: {
                    HStack(spacing: 12) {
                        if model.editing { TickBox(on: on).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                        Text(n.title).font(Face.ui(16, .medium)).foregroundStyle(Ink.text).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .growsInto(n.id)
                }
                .buttonStyle(RowPress())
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
        .contentMargins(.leading, 20, for: .scrollContent)
        // Room to bring the last page clear of the soft right edge.
        .contentMargins(.trailing, 80, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollPosition($at)
        // On the right the pages themselves go into the paper. Nothing lies over them.
        .mask {
            HStack(spacing: 0) {
                Color.black
                LinearGradient(stops: [
                    .init(color: .black, location: 0), .init(color: .black.opacity(0.86), location: 0.23), .init(color: .black.opacity(0.5), location: 0.51),
                    .init(color: .black.opacity(0.16), location: 0.77), .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing).frame(width: 78)
            }
            .padding(.vertical, -20)
        }
        // A new note goes first, so the row goes back to its start to show it.
        .onChange(of: notes.first?.id) { withAnimation(.house) { at.scrollTo(edge: .leading) } }
    }
}

/// One page: the title, then the first lines as they are in the note, fading out at the foot. The day is written under it.
/// In edit mode a tap ticks the box in its corner. The writing does not grow with the phone's text size.
struct NotePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.zoomPage) private var page
    let note: Note

    var on: Bool { model.editing && model.selected.contains(note.id) }
    var ink: Color { Ink.page }

    var body: some View {
        Button {
            if model.editing { model.toggleSelected(note.id) } else { model.growNote(note.id, from: page) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(note.title).font(.custom("Newsreader-SemiBold", fixedSize: 15)).foregroundStyle(Ink.text).lineLimit(2)
                    writing
                }
                .padding(.horizontal, 11).padding(.top, 12)
                .frame(width: 128, height: 152, alignment: .topLeading)
                .background(Ink.card)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(on ? Ink.ink : Ink.rule, lineWidth: on ? 1.5 : 1))
                .overlay(alignment: .bottomTrailing) { if model.editing { TickBox(on: on, size: 20).padding(8).transition(.scale(scale: 0.6).combined(with: .opacity)) } }
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.84), .init(color: .black.opacity(on ? 1 : 0.45), location: 1)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Ink.ink.opacity(0.05), radius: 1, y: 1)
                .shadow(color: Ink.ink.opacity(0.06), radius: 8, y: 6)
                .growsInto(note.id, radius: 6)
                HStack(spacing: 5) {
                    Text(note.updatedAt.shortWhen).font(Face.ui(12)).foregroundStyle(Ink.soft)
                }
                .frame(height: 16).padding(.leading, 2)
            }
            .modifier(EdgeBlur())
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
                        Circle().strokeBorder(Ink.ink, lineWidth: 1).background(Circle().fill(item.checked ? Ink.ink : .clear)).frame(width: 7, height: 7)
                        Text(item.name).font(.custom("Newsreader-Regular", fixedSize: 10.5)).strikethrough(item.checked).foregroundStyle(item.checked ? Ink.soft : ink).lineLimit(1)
                    }
                    .frame(height: 14)
                }
            }
        }
    }
}

/// A page that slides into the right edge blurs a little there, more the further it goes.
struct EdgeBlur: ViewModifier {
    /// Where the soft edge starts, measured from the page's own left side.
    @State private var from: CGFloat = 1000
    private let zone: CGFloat = 64

    func body(content: Content) -> some View {
        ZStack {
            content.mask { cut(.black, .clear) }
            if from < 140 { content.blur(radius: 1.8).mask { cut(.clear, .black) }.accessibilityHidden(true) }
        }
        .onGeometryChange(for: CGFloat.self) { g in
            let seen = g.bounds(of: .scrollView(axis: .horizontal))?.maxX ?? 1000
            return min(1000, seen - 64)
        } action: { from = $0 }
    }

    func cut(_ a: Color, _ b: Color) -> some View {
        GeometryReader { g in
            let w = g.size.width + 40
            LinearGradient(stops: [
                .init(color: a, location: min(1, max(0, (from + 20 + zone * 0.15) / w))),
                .init(color: b, location: min(1, max(0, (from + 20 + zone * 0.75) / w))),
            ], startPoint: .leading, endPoint: .trailing)
            .frame(width: w, height: g.size.height + 40).offset(x: -20, y: -20)
        }
    }
}

/// Stacks three to a row, on Home, on All stacks and while editing. The first column's band starts on the page's left margin,
/// the third one's ends on the right margin, and the middle one is centred. In edit mode a tap selects.
struct SmallFolders: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    let folders: [(name: String, count: Int)]
    var editing = false
    /// Where each stack's drawing is on the screen now.
    @State private var spots: [String: CGPoint] = [:]

    var body: some View {
        // The drawing, the name and, on Home, the day it last changed, then the gap to the next row.
        let row: CGFloat = editing ? 163 + 20 : 180 + 18
        GeometryReader { g in
            let x: [CGFloat] = [-22, (g.size.width - 148) / 2, g.size.width - 126]
            ZStack(alignment: .topLeading) {
                ForEach(Array(folders.enumerated()), id: \.element.name) { i, f in
                    place(f).offset(x: x[i % 3], y: CGFloat(i / 3) * row)
                }
            }
        }
        .frame(height: CGFloat((folders.count + 2) / 3) * row)
    }

    @ViewBuilder func place(_ f: (name: String, count: Int)) -> some View {
        Button { if editing { model.toggleFolder(f.name) } else { model.openStack(f.name, from: spots[f.name], calm: calm) } } label: { tile(f.name, f.count) }
            .buttonStyle(Press(scale: 0.95))
    }

    func tile(_ name: String, _ count: Int) -> some View {
        let front = model.notesIn(name).first
        let on = editing && model.selectedFolders.contains(name)
        return VStack(spacing: 0) {
            SmallStack(title: front?.title ?? "", lines: front?.lines ?? [], count: count, band: model.bandOf(name), selected: on)
                .opacity(model.flight?.name == name ? 0 : 1)
                .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { spots[name] = $0 }
            Text(name).font(Face.ui(15, .semibold)).foregroundStyle(Ink.text).lineLimit(1).frame(maxWidth: 116).frame(height: 18).padding(.top, 3)
            if !editing {
                Text(model.lastChanged(name)?.shortWhen ?? "Empty").font(Face.ui(13)).foregroundStyle(Ink.soft).frame(height: 16).padding(.top, 1)
            }
        }
        .frame(width: 148)
        // Selected, the stack keeps its own look and stands on a white card with a thin blue edge.
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Ink.card)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Ink.ink, lineWidth: 1.5))
                .shadow(color: Ink.ink.opacity(0.12), radius: 10, y: 8)
                .padding(.horizontal, 12).padding(.top, -7).padding(.bottom, -8)
                .opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.96)
                .animation(.easeOut(duration: 0.18), value: on)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(count) notes")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The two top corners of every screen, in Liquid Glass.
struct TopBar<L: View, T: View>: View {
    @ViewBuilder var leading: L
    @ViewBuilder var trailing: T
    var body: some View {
        // It starts exactly where the clock's own area ends, as Apple Notes does. No gap of ours on top.
        HStack(alignment: .top, spacing: 8) {
            leading
            Spacer()
            trailing
        }
        .padding(.horizontal, 16)
    }
}

extension View {
    /// The buttons along the top, and the soft edge under them: what scrolls up behind the clock and the buttons
    /// goes blurry and pale. At rest nothing is touched.
    func softTop<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaBar(edge: .top, spacing: 0) { bar() }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(true, for: .bottom)
    }
}

/// Back is a round glass button with only the arrow.
struct BackChip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var before: () -> Void = {}
    /// How deep this page is. A second tap while it is already leaving does nothing.
    @State private var depth = 0
    var body: some View {
        Button {
            #if DEBUG
            NSLog("SPEECH back: %d pages, this one is %d", model.path.count, depth)
            #endif
            before()
            if model.path.isEmpty { dismiss() } else if model.path.count == depth { model.path.removeLast() }
        } label: { ChipIcon(systemName: "chevron.left") }
            .onAppear { depth = model.path.count }
            .buttonStyle(Press(scale: 0.9))
            .accessibilityLabel("Back")
    }
}

/// Select all, on the left while editing.
struct SelectAllChip: View {
    @Environment(AppModel.self) private var model
    var folders = false
    var ids: [String] = []
    var body: some View {
        let every = folders ? Set(model.folders.map { $0.name }) : Set(ids)
        let now = folders ? model.selectedFolders : model.selected
        let all = !every.isEmpty && now == every
        Button { withAnimation(.house) { if folders { model.selectedFolders = all ? [] : every } else { model.selected = all ? [] : every } } } label: { ChipText(text: all ? "Select none" : "Select all") }
            .buttonStyle(Press())
            .sensoryFeedback(.selection, trigger: now)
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

/// One button that shows the view you are in. A tap goes to the next one.
struct ViewButton: View {
    @Binding var grid: Bool
    var body: some View {
        Button { withAnimation(.house) { grid.toggle() } } label: {
            ChipIcon(systemName: grid ? "square.grid.2x2" : "line.3.horizontal").contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(Press(scale: 0.9))
        .sensoryFeedback(.selection, trigger: grid)
        .accessibilityLabel(grid ? "Boxes. Tap for lines" : "Lines. Tap for boxes")
    }
}

/// Large Newsreader title in cool black with a grey line under it.
struct PageTitle: View {
    let title: String
    let sub: String
    var size: CGFloat = 34
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(Face.serif(size, bold: true)).foregroundStyle(Ink.text).lineLimit(1)
            Text(sub).font(Face.ui(size > 30 ? 15 : 13)).foregroundStyle(Ink.soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.bottom, size > 30 ? 20 : 14)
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
    @State private var moving = false
    var allPinned: Bool { let s = model.notes.filter { model.selected.contains($0.id) }; return !s.isEmpty && s.allSatisfy { $0.pinned } }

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
                        action("shelf", "Shelf", Ink.ink, on: count > 0) { model.shelving = .stacks(model.selectedFolders.sorted()) }
                        action("pencil", "Rename", Ink.ink, on: count == 1) { newName = model.selectedFolders.first ?? ""; renaming = true }
                    }
                    else {
                        action(allPinned ? "pin.slash" : "pin", allPinned ? "Unpin" : "Pin", Ink.ink, on: count > 0) { withAnimation(.house) { model.pinSelected(!allPinned) } }
                        action("stack", "Move", Ink.ink, on: count > 0) { moving = true }
                    }
                    action("trash", "Delete", Ink.live, on: count > 0) { confirm = true }
                }
                .padding(.horizontal, 6)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
            .confirmationDialog("Move to", isPresented: $moving, titleVisibility: .visible) {
                ForEach(model.folders, id: \.name) { f in Button(f.name) { withAnimation(.house) { model.moveSelected(to: f.name) } } }
            }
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
                if icon == "stack" { StackIcon(size: 18, line: 2).frame(height: 19) } else if icon == "shelf" { ShelfIcon(size: 19, line: 2).frame(height: 19) } else { Image(systemName: icon).font(.system(size: 16, weight: .medium)).frame(height: 19) }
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
                // A tap starts listening, with the same circle as a new note. Typing is one tap further.
                Button { model.seek() } label: {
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
        .sensoryFeedback(.success, trigger: model.tick) { _, _ in Prefs.written }
        .sensoryFeedback(.impact(weight: .light), trigger: model.compose) { _, new in new == .ask }
        .sensoryFeedback(.warning, trigger: model.warn)
    }
}

/// The frame every list screen shares: paper, scrolling content, the fade, the bottom bar, the top corners.
struct ListScreen<Content: View, T: View>: View {
    @Environment(AppModel.self) private var model
    /// From the bottom of the top buttons to the content.
    var top: CGFloat = 22
    /// The All folders page: the bottom bar and "Select all" act on folders.
    var folders = false
    /// The notes on this page, for "Select all".
    var ids: [String] = []
    /// Which page this is, for the notes that grow out of it.
    var page = ""
    /// Something to do as Back is tapped.
    var leave: () -> Void = {}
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
            .softTop {
                TopBar {
                    if model.editing { SelectAllChip(folders: folders, ids: ids) } else { BackChip(before: leave) }
                } trailing: { trailing }
            }
            BottomFade()
            BottomBar(folders: folders)
        }
        }
        .environment(\.zoomPage, page)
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
        ListScreen(top: 10, ids: notes.map(\.id), page: "stack:" + name + ":", leave: { model.closeStack(name) }) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    // Its place is kept until the picture has landed; then it opens.
                    Group { if model.flight?.name == name { Color.clear } else { StackSprite() } }
                        .frame(width: 54, height: 64)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { if model.flight?.back != true { model.slotTop = $0 } }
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
            ViewButton(grid: $grid)
        }
    }

    func lower(_ s: String) -> String { s == "Today" || s == "Yesterday" ? s.lowercased() : s }
}

/// Every note, newest first, as boxes two to a row or as a list.
struct RecentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("recentAsGrid") private var grid = true

    var body: some View {
        ListScreen(top: 12, ids: model.notes.map(\.id), page: "recent:") {
            VStack(spacing: 0) {
                PageTitle(title: "Recent notes", sub: model.editing ? "Tap notes to select them" : "Every note, newest first", size: 30)
                NoteGrid(notes: model.notes.sorted { $0.updatedAt > $1.updatedAt }, grid: grid)
            }
            .padding(.horizontal, 16)
        } trailing: {
            EditChip()
            ViewButton(grid: $grid)
        }
    }
}

/// Every stack, three to a row, with its name and the day it last changed.
struct AllFoldersView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let folders = model.folders
        ListScreen(folders: true) {
            VStack(spacing: 0) {
                PageTitle(title: "Stacks", sub: model.editing ? "Tap stacks to select them" : "\(folders.count) stack\(folders.count == 1 ? "" : "s")")
                SmallFolders(folders: folders, editing: model.editing)
                    .animation(.house, value: model.editing)
            }
            .padding(.horizontal, 16)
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
    @Environment(\.zoomPage) private var page
    let id: String
    var scale: CGFloat = 0.97
    var radius: CGFloat = 20
    @ViewBuilder var label: Label
    var body: some View {
        Button {
            if model.editing { model.toggleSelected(id) } else { model.growNote(id, from: page) }
        } label: { label.growsInto(id, radius: radius) }
            .buttonStyle(Press(scale: scale))
    }
}

private struct Tick: View {
    let done: Bool
    let size: CGFloat
    var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: size, weight: .regular)).foregroundStyle(Ink.ink)
    }
}

/// Box view: the day, the name, and purposely tiny text, so the box shows almost the whole note.
struct NoteCard: View {
    @Environment(AppModel.self) private var model
    let note: Note
    var body: some View {
        let on = model.editing && model.selected.contains(note.id)
        let total = note.list.items.count
        NoteTap(id: note.id) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(note.updatedAt.shortWhen).font(Face.ui(12)).foregroundStyle(Ink.soft)
                    Spacer(minLength: 4)
                    if model.editing { TickBox(on: on, size: 20).frame(height: 16).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                }
                .frame(height: 16).padding(.bottom, 8)
                Text(note.title).font(Face.serif(18, bold: true)).foregroundStyle(Ink.text)
                    .lineLimit(2).multilineTextAlignment(.leading).padding(.bottom, 8)
                VStack(alignment: .leading, spacing: 0) {
                    if note.kind == "text" {
                        Text(note.paragraphs.isEmpty ? "Empty" : note.paragraphs.joined(separator: "\n")).font(Face.serif(10)).lineSpacing(3.5)
                            .foregroundStyle(Ink.note).lineLimit(11).multilineTextAlignment(.leading)
                    } else if note.kind == "poem" {
                        // A poem keeps its lines, in italic, with a thin rule down the left.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(note.poemLines.filter { !$0.isEmpty }.prefix(10).enumerated()), id: \.offset) { _, l in
                                Text(l).font(Face.italic(10)).lineLimit(1).foregroundStyle(Ink.note).frame(height: 15)
                            }
                        }
                        .padding(.leading, 9)
                        .overlay(alignment: .leading) { Rectangle().fill(Ink.rule).frame(width: 1) }
                    } else {
                        ForEach(note.list.items.prefix(10)) { it in
                            HStack(spacing: 6) {
                                Tick(done: it.checked, size: 9)
                                Text(it.name).font(Face.serif(10)).strikethrough(it.checked).lineLimit(1)
                                    .foregroundStyle(it.checked ? Ink.soft : Ink.note)
                            }
                            .frame(height: 15)
                        }
                        if total == 0 { Text("Empty").font(Face.serif(10)).foregroundStyle(Ink.soft) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                if total > 0 && !note.isWritten {
                    HStack(spacing: 10) {
                        Track(part: Double(note.done) / Double(total))
                        Text("\(note.done) of \(total)").font(Face.ui(11)).monospacedDigit().foregroundStyle(Ink.soft)
                    }
                    .frame(height: 14).padding(.top, 12)
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: 248)
            .modifier(CardFace(on: on, radius: 20))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// List view: the name and the day on the first line, the note's first items on the second.
struct NoteRowCard: View {
    @Environment(AppModel.self) private var model
    let note: Note
    var body: some View {
        let on = model.editing && model.selected.contains(note.id)
        let total = note.list.items.count
        NoteTap(id: note.id, scale: 0.98, radius: 16) {
            HStack(spacing: 12) {
                if model.editing { TickBox(on: on).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(note.title).font(Face.serif(16, bold: true)).foregroundStyle(Ink.text).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(note.updatedAt.shortWhen).font(Face.ui(12)).foregroundStyle(Ink.soft).lineLimit(1).layoutPriority(1)
                    }
                    .frame(height: 22)
                    HStack(spacing: 10) {
                        // The first items run along one line and fade out where they meet the count.
                        Color.clear.frame(maxWidth: .infinity).frame(height: 20)
                            .overlay(alignment: .leading) {
                                HStack(spacing: 12) {
                                    if note.isWritten {
                                        Text(note.preview).font(note.kind == "poem" ? Face.italic(14) : Face.serif(14)).lineLimit(1).foregroundStyle(Ink.page)
                                    }
                                    ForEach(note.isWritten ? [] : Array(note.list.items.prefix(4))) { it in
                                        HStack(spacing: 6) {
                                            Tick(done: it.checked, size: 11)
                                            Text(it.name).font(Face.serif(14)).strikethrough(it.checked).lineLimit(1)
                                                .foregroundStyle(it.checked ? Ink.soft : Ink.text)
                                        }
                                    }
                                    if total == 0 && !note.isWritten { Text("Empty").font(Face.serif(14)).foregroundStyle(Ink.soft) }
                                }
                                .fixedSize()
                            }
                            .clipped()
                            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                        if total > 0 && !note.isWritten {
                            Track(part: Double(note.done) / Double(total)).frame(width: 28)
                            Text("\(note.done) of \(total)").font(Face.ui(11)).monospacedDigit().foregroundStyle(Ink.soft)
                        }
                    }
                    .frame(height: 20)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(CardFace(on: on, radius: 16))
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
