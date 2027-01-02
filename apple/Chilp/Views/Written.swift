import SwiftUI
import ChilpCore

/// A written note as it is laid out: one left edge, a blank line between parts, and nothing louder than the words.
struct Written: View {
    @Environment(AppModel.self) private var model
    let note: Note
    let scale: CGFloat
    let edge = Color(red: 213 / 255, green: 208 / 255, blue: 196 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Format.blocks(note.body)) { b in part(b).transition(.blurReplace) }
        }
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "xchilp", let n = model.notes.first(where: { "/" + $0.title == url.path(percentEncoded: false) }) else { return .systemAction }
            model.path.append(.note(n.id))
            return .handled
        })
    }

    @ViewBuilder func part(_ b: Format.Block) -> some View {
        switch b.what {
        case .gap: Color.clear.frame(height: 26 * scale)
        case .p: words(b.spans)
        case .quote:
            words(b.spans).padding(.leading, 17)
                .overlay(alignment: .leading) { Rectangle().fill(edge).frame(width: 3) }
                .padding(.vertical, 8)
        case .mono:
            Text(b.words).font(.system(size: 15 * scale, design: .monospaced)).foregroundStyle(Ink.text).padding(.vertical, 4 * scale)
        case .heading(let big, let folded, let hidden): heading(b, big, folded, hidden)
        case .item(let kind, let deep, let n, let on): item(b, kind, deep, n, on)
        case .table(let head, let rows): TableGrid(head: head, rows: rows, scale: scale).padding(.vertical, 4)
        }
    }

    func words(_ s: [Format.Span], size: CGFloat = 19, line: CGFloat = 26, bold: Bool = false, dim: Bool = false) -> some View {
        let air = Face.air(bold ? "Newsreader-SemiBold" : "Newsreader-Regular", size * scale, line * scale)
        return Text(Self.text(s, size: size * scale, bold: bold, dim: dim))
            .lineSpacing(air).padding(.vertical, air / 2)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Only what can be tapped is blue, and a link is told by its line.
    static func text(_ spans: [Format.Span], size: CGFloat, bold: Bool, dim: Bool) -> AttributedString {
        var out = AttributedString()
        for s in spans {
            var a = AttributedString(s.text)
            a.font = s.look.bold || bold ? Face.serif(size, bold: true) : s.look.italic ? Face.italic(size) : Face.serif(size)
            a.foregroundColor = dim ? Ink.soft : Ink.text
            if s.look.under || s.look.link { a.underlineStyle = .single }
            if s.look.out || dim { a.strikethroughStyle = .single }
            if s.look.high { a.backgroundColor = Ink.mark }
            if s.look.link {
                var u = URLComponents()
                u.scheme = "xchilp"; u.host = "note"; u.path = "/" + s.text
                a.link = u.url
                a.foregroundColor = Ink.ink
            }
            out += a
        }
        return out
    }

    /// The arrow shows only when there is something folded away. Holding a heading folds it.
    func heading(_ b: Format.Block, _ big: Bool, _ folded: Bool, _ hidden: Int) -> some View {
        HStack(spacing: 6) {
            words(b.spans, size: big ? 23 : 19, line: big ? 29 : 26, bold: true)
            if folded { Image(systemName: "chevron.right").font(.system(size: 13 * scale, weight: .semibold)).foregroundStyle(Ink.ink) }
        }
        .contentShape(Rectangle())
        .gesture(TapGesture().onEnded { model.touchBody(note.id, b.at) }, isEnabled: folded)
        .onLongPressGesture(minimumDuration: 0.4) { model.touchBody(note.id, b.at) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(folded ? [.isHeader, .isButton] : .isHeader)
        .accessibilityLabel(folded ? "\(b.words), \(hidden) line\(hidden == 1 ? "" : "s"), folded" : b.words)
        .accessibilityAction { model.touchBody(note.id, b.at) }
    }

    @ViewBuilder func item(_ b: Format.Block, _ kind: Format.Kind, _ deep: Int, _ n: Int, _ on: Bool) -> some View {
        if kind == .check {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20 * scale, weight: .light)).foregroundStyle(Ink.ink)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: on)
                words(b.spans, dim: on).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3 * scale).padding(.leading, CGFloat(deep) * 26)
            .contentShape(Rectangle())
            .onTapGesture { model.touchBody(note.id, b.at) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(b.words)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.touchBody(note.id, b.at) }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(kind == .dot ? "•" : kind == .dash ? "–" : "\(n).").font(Face.serif(19 * scale)).monospacedDigit().foregroundStyle(Ink.text)
                    .frame(width: 20 * scale, alignment: kind == .num ? .trailing : .center)
                words(b.spans)
            }
            .padding(.leading, CGFloat(deep) * 26)
        }
    }
}

extension Face {
    /// What to add between lines so that each one is `line` high.
    static func air(_ name: String, _ size: CGFloat, _ line: CGFloat) -> CGFloat {
        max(0, line - (UIFont(name: name, size: size)?.lineHeight ?? line))
    }
}

/// Things side by side, each with its share of the width, all as tall as the tallest.
private struct Shares: Layout {
    let of: [CGFloat]
    /// What each one needs at the very least. What is left over is shared out.
    let least: [CGFloat]
    func widths(_ w: CGFloat) -> [CGFloat] {
        let all = max(0.01, of.reduce(0, +)), need = max(0.01, least.reduce(0, +))
        if need >= w { return least.map { w * $0 / need } }
        return zip(of, least).map { $1 + (w - need) * $0 / all }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320, each = widths(w)
        var h: CGFloat = 0
        for (i, v) in subviews.enumerated() where i < each.count { h = max(h, v.sizeThatFits(ProposedViewSize(width: each[i], height: nil)).height) }
        return CGSize(width: w, height: h)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let each = widths(bounds.width)
        var x = bounds.minX
        for (i, v) in subviews.enumerated() where i < each.count {
            v.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: each[i], height: bounds.height))
            x += each[i]
        }
    }
}

/// Thin grey lines and a bold first row. A row that has just been said glows for a moment.
struct TableGrid: View {
    let head: [String]
    let rows: [[String]]
    var scale: CGFloat = 1
    /// A row to show pale, counted from the head.
    var faded = -1
    @State private var fresh = -1
    private let edge = Color(red: 213 / 255, green: 208 / 255, blue: 196 / 255)

    /// What is left over goes to the columns that have more than one word to a cell.
    var shares: [CGFloat] {
        let n = max(head.count, rows.map(\.count).max() ?? 0)
        return (0..<max(1, n)).map { i in
            let cells = ([head] + rows).map { i < $0.count ? $0[i] : "" }
            let longest = cells.map(\.count).max() ?? 0, word = cells.flatMap { $0.split(separator: " ").map(\.count) }.max() ?? 0
            return CGFloat(min(40, longest) - min(40, word)) + 0.5
        }
    }
    /// Every column is at least as wide as its longest word, so no word is ever cut.
    var least: [CGFloat] {
        let size = UIFontMetrics.default.scaledValue(for: 16 * scale)
        let bold = UIFont(name: "Newsreader-SemiBold", size: size) ?? .boldSystemFont(ofSize: size), plain = UIFont(name: "Newsreader-Regular", size: size) ?? .systemFont(ofSize: size)
        return shares.indices.map { i in
            var most: CGFloat = 0
            for (k, r) in ([head] + rows).enumerated() where i < r.count {
                let font = k == 0 ? bold : plain
                for w in r[i].split(separator: " ") { most = max(most, (String(w) as NSString).size(withAttributes: [.font: font]).width) }
            }
            return min(150, ceil(most)) + 20
        }
    }

    var body: some View {
        let s = Shares(of: shares, least: least), headed = head.contains { !$0.isEmpty }
        VStack(spacing: 0) {
            if headed { row(head, s, bold: true) }
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 || headed { Rectangle().fill(edge).frame(height: 1) }
                row(r, s, bold: false)
                    .background { if i == fresh { Glow().id(rows.count) } }
                    .opacity(i + 1 == faded ? 0.4 : 1)
                    .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(edge, lineWidth: 1))
        .onChange(of: rows.count) { old, new in fresh = new > old ? new - 1 : -1 }
    }

    private func row(_ cells: [String], _ s: Shares, bold: Bool) -> some View {
        s {
            ForEach(0..<s.of.count, id: \.self) { c in
                Text(c < cells.count ? cells[c] : "").font(Face.serif(16 * scale, bold: bold)).foregroundStyle(Ink.text)
                    .lineSpacing(Face.air("Newsreader-Regular", 16 * scale, 21 * scale))
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 9).padding(.top, 8).padding(.bottom, 9)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .overlay(alignment: .leading) { if c > 0 { Rectangle().fill(edge).frame(width: 1) } }
            }
        }
        .accessibilityElement(children: .combine)
    }

    struct Glow: View {
        @State private var on = true
        var body: some View { Ink.ink.opacity(on ? 0.14 : 0).onAppear { withAnimation(.easeOut(duration: 1.5)) { on = false } } }
    }
}

/// The title. While one is being thought of it breathes in grey, then the words come up. A tap changes it, and one the person chose stays.
struct TitleLine: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    let note: Note
    @State private var draft: String?
    @FocusState private var typing: Bool

    var naming: Bool { model.naming.contains(note.id) }

    var body: some View {
        Group {
            if draft != nil {
                TextField("Title", text: Binding(get: { draft ?? "" }, set: { draft = String($0.prefix(80)) }))
                    .focused($typing).submitLabel(.done).onSubmit(save)
                    .onChange(of: typing) { _, on in if !on { save() } }
                    .tint(Ink.ink)
                    .accessibilityLabel("Title")
            } else if naming && !calm {
                words.phaseAnimator([0.5, 0.24]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 0.52) }
            } else {
                words.opacity(naming ? 0.4 : 1).id(note.title).transition(.blurReplace)
            }
        }
        .font(Face.serif(28, bold: true)).foregroundStyle(Ink.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.42), value: note.title)
        .animation(.easeOut(duration: 0.3), value: naming)
        .sensoryFeedback(.selection, trigger: draft != nil) { _, on in on }
    }

    var words: some View {
        Text(note.title)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
            .onTapGesture {
                draft = note.title
                // Focus asked for before the field is on screen is dropped.
                Task { try? await Task.sleep(for: .milliseconds(60)); typing = true }
            }
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Double tap to change it")
    }

    func save() {
        guard let d = draft?.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        draft = nil
        if !d.isEmpty, d != note.title { model.setTitle(note.id, d) }
    }
}

/// Each format, looking like itself, with what to say for it.
struct JustSay: View {
    static let rows: [(String, String, String)] = [
        ("h1", "Heading", "“New heading, food”"), ("h2", "Subheading", "“Smaller heading, drinks”"), ("b", "Bold", "“Make Friday bold”"), ("i", "Italic", "“Italic on maybe”"),
        ("u", "Underline", "“Underline passport”"), ("s", "Crossed out", "“Cross out Tuesday”"), ("m", "Highlight", "“Highlight the date”"), ("q", "Quote", "“Quote that”"),
        ("", "Checklist", "“Make these a checklist”"), ("", "1. Numbers", "“Number these”"), ("", "• Points", "“Make these points”"), ("", "Table", "“Put these in a table”"), ("", "Fold away", "“Fold the old set list”"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Just say it").font(Face.serif(26, bold: true)).foregroundStyle(Ink.text).padding(.horizontal, 4)
                Text("Hold the button and talk. No menus to learn.").font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                VStack(spacing: 0) {
                    ForEach(Array(Self.rows.enumerated()), id: \.offset) { i, r in
                        if i > 0 { Rectangle().fill(Color(red: 233 / 255, green: 230 / 255, blue: 222 / 255)).frame(height: 1) }
                        HStack(spacing: 0) {
                            sample(r.0, r.1).frame(width: 134, alignment: .leading)
                            Text(r.2).font(Face.ui(15)).foregroundStyle(Ink.soft)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 2)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.large])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.visible)
        .presentationBackground(Ink.sheet)
    }

    @ViewBuilder func sample(_ look: String, _ t: String) -> some View {
        let s = Text(t).foregroundStyle(Ink.text)
        switch look {
        case "h1": s.font(Face.serif(21, bold: true))
        case "h2", "b": s.font(Face.serif(18, bold: true))
        case "i": s.font(Face.italic(18))
        case "u": s.font(Face.serif(18)).underline()
        case "s": s.font(Face.serif(18)).strikethrough()
        case "m": s.font(Face.serif(18)).background(Ink.mark)
        case "q": s.font(Face.serif(18)).padding(.leading, 13).overlay(alignment: .leading) { Rectangle().fill(Color(red: 213 / 255, green: 208 / 255, blue: 196 / 255)).frame(width: 3) }
        default: s.font(Face.serif(18))
        }
    }
}

/// "In my TTG notes, add…": the note it will go to shows at the top while it is still being said, and a table fills in.
struct GoesTo: View {
    @Environment(AppModel.self) private var model
    let words: [String]

    private var to: (note: Note, text: String)? {
        let said = words.joined(separator: " ")
        for c in Format.addTo(said) { if let n = model.meant(c.name) { return (n, c.text) } }
        guard let name = Format.begun(said), let n = model.meant(name) else { return nil }
        return (n, "")
    }

    var body: some View {
        let to = to
        ZStack(alignment: .topLeading) {
            if let to { card(to.note, to.text).transition(.opacity.combined(with: .offset(y: -8))) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.timingCurve(0.22, 0.9, 0.24, 1, duration: 0.32), value: to?.note.id)
    }

    func card(_ n: Note, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Goes to").font(Face.ui(13)).foregroundStyle(Ink.soft).padding(.bottom, 2)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(n.title).font(Face.serif(28, bold: true)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(n.folder.isEmpty ? "On its own" : "in \(n.folder)").font(Face.ui(13)).foregroundStyle(Ink.soft)
            }
            .padding(.bottom, 12)
            if n.kind == "text", let last = Format.blocks(n.body).last(where: { $0.what != .gap }), case .table(let head, let rows) = last.what {
                TableGrid(head: head, rows: rows.suffix(1) + (text.isEmpty ? [] : [Format.cellsFrom(text, head.count)]), faded: rows.isEmpty ? -1 : 1)
            }
        }
    }
}
