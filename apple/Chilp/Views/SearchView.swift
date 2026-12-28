import SwiftUI
import ChilpCore

/// The answers: what was asked stays at the top, the note that answers best is a page, and the others are lines under it.
/// The same button asks again, and the field is there for typing.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var said = ""
    @State private var typed = ""
    @FocusState private var keyboard: Bool

    struct Hit: Identifiable { let note: Note; let score: Int; var id: String { note.id } }

    /// The words to look for.
    var asked: [String] { typed.trimmingCharacters(in: .whitespaces).isEmpty ? [] : Find.words(typed) }
    var hits: [Hit] {
        let q = asked
        guard !q.isEmpty else { return [] }
        var found: [Hit] = []
        for n in model.notes {
            let score = Find.score(title: n.title, lines: n.lines, asked: q)
            if score > 0 { found.append(Hit(note: n, score: score)) }
        }
        // The best answer first. When two are as good, the newer one.
        found.sort { (a: Hit, b: Hit) -> Bool in
            if a.score != b.score { return a.score > b.score }
            return a.note.updatedAt > b.note.updatedAt
        }
        return Array(found.prefix(30))
    }

    var body: some View {
        ComposeHost(active: true, search: true) {
            ZStack(alignment: .bottom) {
                Ink.paper.ignoresSafeArea()
                results(hits)
                BottomFade()
                field
            }
        }
        .environment(\.zoomPage, "search:")
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: model.questions, initial: true) { take() }
        .sensoryFeedback(.impact(weight: .light), trigger: model.compose) { _, new in new == .ask }
    }

    /// A new question, asked out loud or not at all yet.
    func take() {
        let q = model.searchQuery
        said = q.isEmpty ? "" : q.prefix(1).uppercased() + q.dropFirst()
        typed = q.isEmpty ? "" : Find.words(q).joined(separator: " ")
        guard model.wantsKeyboard else { return }
        model.wantsKeyboard = false
        // Focus asked for before the page is on screen is dropped.
        Task { try? await Task.sleep(for: .milliseconds(160)); keyboard = true }
    }

    func results(_ hits: [Hit]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !asked.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").font(.system(size: 12))
                        Text(hits.isEmpty ? "No notes" : "\(hits.count) note\(hits.count == 1 ? "" : "s")").font(Face.ui(13)).contentTransition(.numericText())
                    }
                    .foregroundStyle(Ink.soft).padding(.horizontal, 4).padding(.bottom, 4)
                }
                Text(asked.isEmpty ? "What are you looking for?" : said.isEmpty ? typed : said)
                    .font(Face.serif(26)).foregroundStyle(asked.isEmpty ? Ink.text.opacity(0.35) : Ink.text)
                    .padding(.horizontal, 4).padding(.bottom, 16)
                if hits.isEmpty && !asked.isEmpty {
                    Text("Nothing with \(asked.map { "“\($0)”" }.joined(separator: " or ")) in it yet.").font(Face.ui(15)).foregroundStyle(Ink.soft).padding(.horizontal, 4)
                }
                ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
                    Button { keyboard = false; model.growNote(h.note.id, from: "search:") } label: { if i == 0 { best(h.note) } else { row(h.note) } }
                        .buttonStyle(Press(scale: 0.985))
                        .accessibilityLabel("\(h.note.title), \(h.note.folder), \(h.note.updatedAt.shortWhen)")
                        .modifier(RiseIn(order: i + 1))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .softTop { TopBar { BackChip() } trailing: { EmptyView() } }
    }

    /// The note that answers best, as a page.
    func best(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(n.title).font(Face.serif(22, bold: true)).foregroundStyle(Ink.text).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            passage(n, around: true).font(Face.serif(18)).lineSpacing(5).multilineTextAlignment(.leading).lineLimit(5)
            place(n)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 15)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.rule, lineWidth: 1))
        .shadow(color: Ink.ink.opacity(0.08), radius: 11, y: 8)
        .growsInto(n.id, radius: 6)
        .padding(.bottom, 20)
    }

    func row(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(n.title).font(Face.ui(16, .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(n.updatedAt.shortWhen).font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            passage(n, around: false).font(Face.serif(18)).lineSpacing(4).multilineTextAlignment(.leading).lineLimit(3)
            place(n).padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 15).padding(.bottom, 16)
        .overlay(alignment: .top) { Rectangle().fill(Ink.rule).frame(height: 1) }
        .contentShape(Rectangle())
        .growsInto(n.id)
    }

    func place(_ n: Note) -> some View {
        HStack(spacing: 4) { StackIcon(size: 13, line: 2); Text(n.folder).font(Face.ui(13)) }.foregroundStyle(Ink.soft)
    }

    /// The line that answers, with the word marked. Around it, in grey, the lines before and after.
    func passage(_ n: Note, around: Bool) -> Text {
        let q = asked, lines = n.lines, gap = n.isWritten ? (n.kind == "poem" ? " / " : " ") : ", "
        guard let at = lines.firstIndex(where: { l in l.split(separator: " ").contains { Find.same(String($0), q) } }) else {
            return Text(lines.prefix(4).joined(separator: gap)).foregroundStyle(Ink.hint)
        }
        var out = AttributedString()
        func add(_ s: String, _ c: Color) { var a = AttributedString(s); a.foregroundColor = c; out += a }
        if around, at > 0 { add(lines[at - 1] + gap, Ink.hint) }
        for (i, w) in lines[at].split(separator: " ").enumerated() {
            if i > 0 { add(" ", Ink.text) }
            var a = AttributedString(String(w)); a.foregroundColor = Ink.text
            if Find.same(String(w), q) { a.backgroundColor = Ink.mark }
            out += a
        }
        if around, at + 1 < lines.count { add(gap + lines[at + 1], Ink.hint) }
        return Text(out)
    }

    var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.ink)
            TextField("Search anything", text: $typed)
                .font(Face.ui(16)).foregroundStyle(Ink.text)
                .focused($keyboard).submitLabel(.search).autocorrectionDisabled()
                .onChange(of: typed) { if keyboard { said = "" } }
            if !typed.isEmpty {
                Button { typed = ""; said = ""; keyboard = true } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Ink.soft)
                        .frame(width: 22, height: 22).background(Ink.text.opacity(0.1), in: Circle()).contentShape(Rectangle().inset(by: -8))
                }
                .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16).padding(.trailing, 10).frame(height: 44)
        .glassEffect(.regular, in: .capsule)
        .contentShape(Capsule())
        .onTapGesture { keyboard = true }
        // Room for the round button beside it.
        .padding(.leading, 16).padding(.trailing, 82).padding(.bottom, 16)
    }
}
