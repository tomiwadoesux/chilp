import SwiftUI

struct FoldersView: View {
    @Environment(AppModel.self) private var model
    @State private var searching = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("On this phone") {
                    ForEach(model.folders, id: \.name) { f in
                        NavigationLink {
                            FolderView(folder: f.name)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "folder")
                                Text(f.name).font(.body)
                                Spacer()
                                Text("\(f.count)").foregroundStyle(Ink.soft)
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.soft.opacity(0.6))
                            }
                            .padding(.horizontal, 16).frame(minHeight: 52)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 50)
                    }
                }
                section("Recent") {
                    ForEach(model.notes.sorted { $0.updatedAt > $1.updatedAt }.prefix(5)) { n in
                        NavigationLink {
                            NoteView(noteId: n.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(n.title).font(.body.weight(.semibold))
                                Text(preview(n)).font(.subheadline).foregroundStyle(Ink.soft).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                        Divider().padding(.leading, 16)
                    }
                }
                if case .error(let e) = model.phase { Text(e).font(.footnote).foregroundStyle(Ink.live).padding(.horizontal, 4) }
                Text(model.modelStatus).font(.footnote).foregroundStyle(Ink.soft).padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(Ink.paper.ignoresSafeArea())
        .navigationTitle("Folders")
        .safeAreaInset(edge: .bottom) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    NavigationLink {
                        SearchView()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                            Text("Search or ask")
                            Spacer()
                        }
                        .foregroundStyle(Ink.soft)
                        .padding(.horizontal, 18)
                        .frame(height: 50)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)

                    NavigationLink {
                        if let n = model.notes.sorted(by: { $0.updatedAt > $1.updatedAt }).first { NoteView(noteId: n.id, autoTalk: true) }
                    } label: {
                        Image(systemName: "mic.fill")
                            .font(.title2)
                            .foregroundStyle(Ink.paper)
                            .frame(width: 64, height: 64)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(Ink.ink).interactive(), in: .circle)
                    .accessibilityLabel("Hold to talk")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    func preview(_ n: Note) -> String {
        let names = n.list.items.map { $0.name }
        let when = n.updatedAt.formatted(.relative(presentation: .named))
        return when.capitalized + " · " + (names.isEmpty ? "Empty" : names.joined(separator: ", "))
    }

    @ViewBuilder
    func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption).tracking(1).foregroundStyle(Ink.soft).padding(.horizontal, 4)
            VStack(spacing: 0) { content() }
                .background(.white.opacity(0.55), in: .rect(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.7)))
        }
    }
}

struct FolderView: View {
    @Environment(AppModel.self) private var model
    let folder: String

    var body: some View {
        List(model.notes.filter { $0.folder == folder }) { n in
            NavigationLink(n.title) { NoteView(noteId: n.id) }
        }
        .scrollContentBackground(.hidden)
        .background(Ink.paper.ignoresSafeArea())
        .navigationTitle(folder)
    }
}
