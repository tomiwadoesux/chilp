import SwiftUI

private func stacks(_ n: Int) -> String { "\(n) stack\(n == 1 ? "" : "s")" }
/// "today" and "yesterday" are small inside a line. Days and months keep their capital.
private func dayInLine(_ d: Date) -> String { let w = d.shortWhen; return w == "Today" || w == "Yesterday" ? w.lowercased() : w }

/// Books of different heights on a board. Drawn on a 24 point grid.
struct ShelfIcon: View {
    let size: CGFloat
    let line: CGFloat
    var body: some View {
        let u = size / 24
        Path { p in
            func go(_ pts: [(CGFloat, CGFloat)]) {
                p.move(to: CGPoint(x: pts[0].0 * u, y: pts[0].1 * u))
                for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0 * u, y: q.1 * u)) }
            }
            go([(3, 19), (21, 19)])
            go([(6, 19), (6, 6), (10, 6), (10, 19)])
            go([(10, 19), (10, 9), (13.5, 9), (13.5, 19)])
            go([(14.5, 19), (16.7, 8), (20, 8.7), (18, 19)])
        }
        .stroke(style: StrokeStyle(lineWidth: line * u, lineCap: .round, lineJoin: .round))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A shelf: a folder with three index tabs, drawn in the same dots as the stacks and on the same grid (board 31). The tabs carry
/// the names of its three newest stacks, the newest in front, and the front card shows the newest note.
struct SmallShelf: View {
    let stacks: [String]
    let title: String
    let lines: [String]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image("shelf-tabs").interpolation(.none).resizable().frame(width: 148, height: 148)
            tab(2, 84, 13, 38); tab(1, 55, 30, 38); tab(0, 25, 48, 42)
            Text(title).font(.custom("Newsreader-SemiBold", fixedSize: 11.5)).foregroundStyle(Ink.ink).lineLimit(1)
                .frame(width: 94, height: 13, alignment: .leading).offset(x: 27, y: 64)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { _, l in
                    Text(l).font(.custom("Geist-Regular", fixedSize: 8)).foregroundStyle(Ink.soft).lineLimit(1).frame(width: 94, height: 10.5, alignment: .leading)
                }
            }
            .offset(x: 27, y: 80)
        }
        .frame(width: 148, height: 142, alignment: .top)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func tab(_ i: Int, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> some View {
        if i < stacks.count {
            Text(stacks[i]).font(.custom("Geist-SemiBold", fixedSize: 7.5)).tracking(-0.1).foregroundStyle(Ink.ink).lineLimit(1)
                .frame(width: w, height: 11, alignment: .leading).offset(x: x, y: y)
        }
    }
}

/// Shelves three to a row, standing exactly where stacks would, with the name and how many stacks each one holds.
struct ShelfGrid: View {
    @Environment(AppModel.self) private var model
    let shelves: [Shelf]
    var body: some View {
        let row: CGFloat = 180 + 18
        GeometryReader { g in
            let x: [CGFloat] = [-22, (g.size.width - 148) / 2, g.size.width - 126]
            ZStack(alignment: .topLeading) {
                ForEach(Array(shelves.enumerated()), id: \.element.name) { i, s in
                    NavigationLink(value: Route.shelf(s.name)) { tile(s) }
                        .buttonStyle(Press(scale: 0.95))
                        .offset(x: x[i % 3], y: CGFloat(i / 3) * row)
                }
            }
        }
        .frame(height: CGFloat((shelves.count + 2) / 3) * row)
    }

    private func tile(_ s: Shelf) -> some View {
        let front = model.front(of: s)
        return VStack(spacing: 0) {
            SmallShelf(stacks: front.stacks, title: front.note?.title ?? "", lines: front.note?.lines ?? [])
            Text(s.name).font(Face.ui(15, .semibold)).foregroundStyle(Ink.text).lineLimit(1).frame(maxWidth: 116).frame(height: 18).padding(.top, 3)
            Text(stacks(s.stacks.count)).font(Face.ui(13)).foregroundStyle(Ink.soft).frame(height: 16).padding(.top, 1)
        }
        .frame(width: 148)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.name), \(stacks(s.stacks.count))")
    }
}

/// The part of Home under the stacks. With no shelf yet it is one quiet line, which makes the first one.
struct HomeShelves: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionHeading(icon: "shelf", text: model.shelves.isEmpty ? "Shelves" : "Shelves (\(model.shelves.count))")
                Spacer()
                if !model.shelves.isEmpty { NavigationLink(value: Route.shelves) { SeeAll() }.buttonStyle(Press()).accessibilityLabel("See all shelves") }
            }
            .frame(minHeight: 36).padding(.leading, 20).padding(.trailing, 14)
            if model.shelves.isEmpty {
                Button { model.showNewShelf = true } label: {
                    HStack(spacing: 10) {
                        Text("Make a shelf").font(Face.ui(16, .medium)).foregroundStyle(Ink.text)
                        Spacer()
                        Text("Keeps stacks together").font(Face.ui(13)).foregroundStyle(Ink.soft)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .padding(.horizontal, 20)
            } else {
                ShelfGrid(shelves: Array(model.shelves.prefix(6))).padding(.horizontal, 16).padding(.top, 10)
            }
        }
    }
}

struct ShelvesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let n = model.shelves.count
        ListScreen {
            VStack(spacing: 0) {
                PageTitle(title: "Shelves", sub: n == 0 ? "Keeps stacks together. Say “new shelf, church”." : "\(n) shel\(n == 1 ? "f" : "ves")")
                ShelfGrid(shelves: model.shelves).animation(.house, value: model.shelves)
            }
            .padding(.horizontal, 16)
        } trailing: {
            Button { model.showNewShelf = true } label: { ChipIcon(systemName: "plus") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("New shelf")
        }
    }
}

/// One shelf: the stacks that stand on it, the same as everywhere else.
struct ShelfView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let name: String
    @State private var confirm = false

    /// The folder beside the name, the same way a stack's page begins (board 31c).
    private func head(_ on: [(name: String, count: Int)]) -> some View {
        let n = on.map(\.count).reduce(0, +)
        let last = on.compactMap { model.lastChanged($0.name) }.max()
        return HStack(alignment: .center, spacing: 10) {
            Image("shelf-tabs-small").interpolation(.none).resizable().frame(width: 52, height: 52).accessibilityHidden(true)
            Rectangle().fill(Ink.rule).frame(width: 1, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Face.serif(30, bold: true)).foregroundStyle(Ink.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Text(on.isEmpty ? "Nothing on it yet" : "\(stacks(on.count)) · \(n) note\(n == 1 ? "" : "s")" + (last.map { " · last changed \(dayInLine($0))" } ?? ""))
                    .font(Face.ui(13)).foregroundStyle(Ink.soft).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4).padding(.bottom, 16)
    }

    var body: some View {
        let on = model.folders.filter { f in model.shelves.first { $0.name == name }?.stacks.contains(f.name) == true }
        ListScreen {
            VStack(alignment: .leading, spacing: 0) {
                head(on)
                if on.isEmpty {
                    Button { model.shelving = .shelf(name) } label: {
                        Text("Choose stacks").font(Face.ui(15, .semibold)).foregroundStyle(Ink.paper).padding(.horizontal, 18).frame(height: 44).background(Ink.ink, in: Capsule())
                    }
                    .buttonStyle(Press()).padding(.leading, 4)
                } else { SmallFolders(folders: on).animation(.house, value: on.map(\.name)) }
            }
            .padding(.horizontal, 16)
        } trailing: {
            Button { confirm = true } label: { ChipIcon(systemName: "trash") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Take down the shelf")
            if !on.isEmpty { Button { model.shelving = .shelf(name) } label: { ChipIcon(systemName: "stack.plus") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Choose stacks") }
        }
        .alert("Take down \(name)?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Take down", role: .destructive) {
                dismiss()
                let gone = name
                Task { try? await Task.sleep(for: .milliseconds(450)); withAnimation(.house) { model.deleteShelf(gone) } }
            }
        } message: { Text("The shelf goes. Its stacks and notes stay.") }
    }
}

/// Which stacks stand on a shelf, or which shelf some stacks go to.
struct ShelvingSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let what: Shelving
    @State private var making = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        title(heading)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch what {
                case .shelf(let shelf):
                    ForEach(model.folders, id: \.name) { f in
                        let home = model.shelves.first { $0.stacks.contains(f.name) }?.name
                        row(f.name, home == nil || home == shelf ? "\(f.count)" : "On \(home ?? "")", tick: home == shelf) {
                            if home == shelf { model.unshelve(f.name) } else { model.shelve([f.name], on: shelf) }
                        }
                    }
                case .stacks(let all):
                    ForEach(model.shelves, id: \.name) { s in
                        row(s.name, stacks(s.stacks.count), tick: nil) { dismiss(); withAnimation(.house) { model.shelve(all, on: s.name) } }
                    }
                    row("New shelf", "", tick: nil) { making = true }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.visible)
        .presentationBackground(Ink.sheet)
        .sensoryFeedback(.selection, trigger: model.shelves)
        .sheet(isPresented: $making) {
            NewShelfSheet { made in
                if case .stacks(let all) = what { model.shelve(all, on: made) }
                dismiss()
            }
        }
    }

    var heading: String { if case .shelf(let s) = what { return "On \(s)" }; return "Put on a shelf" }
    /// It stays in place while the rows scroll, and the sheet can be pulled down by it.
    func title(_ t: String) -> some View {
        Text(t).font(Face.serif(26, bold: true)).foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 8)
            .contentShape(Rectangle())
    }

    func row(_ name: String, _ side: String, tick: Bool?, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 14) {
                if let tick { TickBox(on: tick) }
                Text(name).font(Face.ui(17, .medium)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(side).font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            .frame(height: 52).contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityAddTraits(tick == true ? .isSelected : [])
    }
}

struct NewShelfSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// What to do with the shelf once it is there.
    let done: (String) -> Void
    @State private var name = ""
    @FocusState private var focused: Bool
    var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New shelf").font(Face.serif(26, bold: true)).foregroundStyle(Ink.text)
            Text("Stacks that belong together stand on it.").font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.top, 6)
            SmallShelf(stacks: [trimmed].filter { !$0.isEmpty }, title: "", lines: []).frame(maxWidth: .infinity).padding(.top, 4).padding(.bottom, 2)
            TextField("Church", text: $name)
                .font(Face.ui(17)).foregroundStyle(Ink.text)
                .focused($focused).submitLabel(.done).onSubmit(create)
                .padding(.horizontal, 16).frame(height: 50)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Ink.ink, lineWidth: 1.5))
                .accessibilityLabel("Name of the shelf")
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text("Cancel").font(Face.ui(16, .semibold)).foregroundStyle(Ink.ink).frame(maxWidth: .infinity).frame(height: 52).glassEffect(.regular, in: .capsule)
                }
                Button(action: create) {
                    Text("Make it").font(Face.ui(16, .semibold)).foregroundStyle(Ink.paper).frame(maxWidth: .infinity).frame(height: 52)
                        .background(Ink.ink.opacity(trimmed.isEmpty ? 0.4 : 1), in: Capsule())
                }
                .disabled(trimmed.isEmpty)
            }
            .buttonStyle(Press(scale: 0.97))
            .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .presentationDetents([.height(410)])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.visible)
        .presentationBackground(Ink.sheet)
        .sensoryFeedback(.success, trigger: model.shelves.count)
        .onAppear { focused = true }
    }

    func create() {
        guard !trimmed.isEmpty else { return }
        let made = model.addShelf(trimmed)
        dismiss()
        done(made)
    }
}
