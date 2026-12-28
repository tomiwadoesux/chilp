import SwiftUI
import ChilpCore

/// Search across every line of every note. Results are lines, not notes.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    struct Hit: Identifiable { let id: String; let note: Note; let line: String }

    var hits: [Hit] {
        let q = Fuzzy.tokens(query)
        guard !q.isEmpty else { return [] }
        return model.notes.flatMap { n in
            n.lines.enumerated().filter { _, line in
                let t = Fuzzy.tokens(line)
                return q.allSatisfy { w in t.contains(where: { $0.hasPrefix(w) }) }
            }.map { Hit(id: n.id + String($0.offset), note: n, line: $0.element) }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Ink.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if query.isEmpty {
                        Text("What are you looking for?").font(Face.serif(28, bold: true)).foregroundStyle(Ink.text)
                        Text("Type a word you remember saying.").font(Face.ui(14)).foregroundStyle(Ink.soft)
                    } else {
                        Text("“\(query)”").font(Face.serif(28, bold: true)).foregroundStyle(Ink.text)
                        Text(hits.isEmpty ? "No lines found" : "\(hits.count) line\(hits.count == 1 ? "" : "s") found")
                            .font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.bottom, 8)
                    }
                    ForEach(hits) { h in
                        NavigationLink(value: Route.note(h.note.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(h.note.folder).font(Face.ui(12.5)).foregroundStyle(Ink.soft)
                                    Spacer()
                                    Text(h.note.updatedAt.shortWhen).font(Face.ui(12.5)).foregroundStyle(Ink.soft)
                                }
                                Text(h.line).font(Face.serif(18)).foregroundStyle(Ink.text)
                                Text(h.note.title).font(Face.ui(12.5)).foregroundStyle(Ink.soft)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .frost(18)
                        }
                        .buttonStyle(Press(scale: 0.98))
                        .transition(.blurReplace)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 58).padding(.bottom, 120)
                .animation(.house, value: query)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.soft)
                TextField("Search anything", text: $query)
                    .font(Face.ui(16)).foregroundStyle(Ink.text)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 16).frame(height: 48)
            .frost(24)
            .padding(.horizontal, 16).padding(.bottom, 10)
        }
        .overlay(alignment: .top) {
            HStack {
                Button { dismiss() } label: { ChipIcon(systemName: "chevron.left") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back")
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 4)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { query = model.searchQuery; focused = query.isEmpty }
        .onChange(of: model.searchQuery) { _, q in query = q }
    }
}
