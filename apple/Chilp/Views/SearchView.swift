import SwiftUI
import ChilpCore

/// Search across every line of every note. Plain text match for v1;
/// search by meaning (on-device embeddings) comes next.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    struct Hit: Identifiable { let id: String; let note: Note; let line: String }

    var hits: [Hit] {
        let q = Fuzzy.tokens(query)
        guard !q.isEmpty else { return [] }
        return model.notes.flatMap { n in
            n.list.items.filter { item in
                let t = Fuzzy.tokens(item.name)
                return q.allSatisfy { w in t.contains(where: { $0.hasPrefix(w) }) }
            }.map { Hit(id: n.id + $0.id, note: n, line: $0.name) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if query.isEmpty {
                    Text("Say or type what you remember.").font(.system(.body, design: .serif)).foregroundStyle(Ink.soft).padding(.top, 30)
                } else if hits.isEmpty {
                    Text("Nothing on this phone matches “\(query)”.").foregroundStyle(Ink.soft).padding(.top, 30)
                }
                ForEach(hits) { h in
                    NavigationLink { NoteView(noteId: h.note.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(h.note.title) · \(h.note.updatedAt.formatted(.relative(presentation: .named)))").font(.footnote).foregroundStyle(Ink.soft)
                            Text(h.line).font(.system(size: 17, design: .serif)).foregroundStyle(Ink.ink)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .glassEffect(.regular, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(Ink.paper.ignoresSafeArea())
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or ask")
    }
}
