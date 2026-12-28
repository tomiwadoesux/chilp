import Foundation

/// How a written note is laid out. The note is one string, a line for each part, with a small mark in front of a line that
/// is more than plain text. Nobody ever sees or types the marks: they are put there by talking. The same rules as format.ts.
///
///   # Heading   ## Subheading   #~ or ##~ a heading that is folded   > quote   ` typewriter letters
///   * point   - dash   1. number   [ ] and [x] checklist   (two spaces in front for each step in)   | a | b | a table row, the first one its head
///   inside a line: **bold** *italic* __underlined__ ~~crossed out~~ ==highlighted== [[Another note]]
public enum Format {
    public struct Look: Equatable, Sendable {
        public var bold = false, italic = false, under = false, out = false, high = false, link = false
        public init() {}
    }
    public struct Span: Equatable, Sendable {
        public var text: String
        public var look: Look
        public init(_ text: String, _ look: Look = Look()) { self.text = text; self.look = look }
    }
    public enum Kind: Equatable, Sendable { case gap, p, h1, h2, quote, mono, dot, dash, num, check, row }

    public struct Block: Identifiable, Equatable, Sendable {
        public enum What: Equatable, Sendable {
            case gap
            case p, quote, mono
            case heading(big: Bool, folded: Bool, hidden: Int)
            case item(Kind, deep: Int, n: Int, on: Bool)
            case table(head: [String], rows: [[String]])
        }
        /// The line it starts on.
        public let at: Int
        public var what: What
        public var spans: [Span]
        public var id: Int { at }
        public var words: String { spans.map(\.text).joined() }
    }

    struct Line {
        var k: Kind
        var text: String
        var deep = 0
        var on = false
        var folded = false
        var isList: Bool { k == .dot || k == .dash || k == .num || k == .check }
        var isHead: Bool { k == .h1 || k == .h2 }
    }

    // MARK: reading

    /// One line cut where its look changes. A mark with no partner is an ordinary character.
    public static func spans(_ text: String, _ look: Look = Look()) -> [Span] {
        var out: [Span] = []
        var plain = ""
        func flush() { if !plain.isEmpty { out.append(Span(plain, look)) }; plain = "" }
        var i = text.startIndex
        let marks = ["**", "__", "~~", "==", "*"]
        outer: while i < text.endIndex {
            let rest = text[i...]
            if rest.hasPrefix("[["), let end = rest.dropFirst(2).range(of: "]]"), end.lowerBound > text.index(i, offsetBy: 2) {
                flush()
                var l = look; l.link = true
                out.append(Span(String(text[text.index(i, offsetBy: 2)..<end.lowerBound]), l))
                i = end.upperBound
                continue
            }
            if let m = marks.first(where: { rest.hasPrefix($0) }) {
                let from = text.index(i, offsetBy: m.count)
                if let end = text[from...].range(of: m), end.lowerBound > from {
                    flush()
                    var l = look
                    switch m {
                    case "**": l.bold = true
                    case "__": l.under = true
                    case "~~": l.out = true
                    case "==": l.high = true
                    default: l.italic = true
                    }
                    out.append(contentsOf: spans(String(text[from..<end.lowerBound]), l))
                    i = end.upperBound
                    continue outer
                }
            }
            plain.append(text[i])
            i = text.index(after: i)
        }
        flush()
        return out
    }

    /// A line without its marks.
    public static func bare(_ raw: String) -> String { spans(line(raw).text).map(\.text).joined() }

    static func line(_ raw: String) -> Line {
        if raw.trimmingCharacters(in: .whitespaces).isEmpty { return Line(k: .gap, text: "") }
        if let m = Router.match("^(##?)(~?) (.*)$", raw) { return Line(k: m[1] == "#" ? .h1 : .h2, text: m[3], folded: !m[2].isEmpty) }
        if raw.hasPrefix("> ") { return Line(k: .quote, text: String(raw.dropFirst(2))) }
        if raw.hasPrefix("` ") { return Line(k: .mono, text: String(raw.dropFirst(2))) }
        if raw.hasPrefix("| ") { return Line(k: .row, text: raw) }
        if let m = Router.match("^((?: {2})*)(\\* |- |1\\. |\\[[ x]\\] )(.*)$", raw) {
            let k: Kind = m[2] == "* " ? .dot : m[2] == "- " ? .dash : m[2] == "1. " ? .num : .check
            return Line(k: k, text: m[3], deep: m[1].count / 2, on: m[2] == "[x] ")
        }
        return Line(k: .p, text: raw)
    }
    static func lines(_ body: String) -> [Line] { body.isEmpty ? [] : body.components(separatedBy: "\n").map(line) }

    static func write(_ l: Line) -> String {
        let pad = String(repeating: "  ", count: l.deep)
        switch l.k {
        case .gap: return ""
        case .h1: return "#\(l.folded ? "~" : "") \(l.text)"
        case .h2: return "##\(l.folded ? "~" : "") \(l.text)"
        case .quote: return "> \(l.text)"
        case .mono: return "` \(l.text)"
        case .dot: return "\(pad)* \(l.text)"
        case .dash: return "\(pad)- \(l.text)"
        case .num: return "\(pad)1. \(l.text)"
        case .check: return "\(pad)[\(l.on ? "x" : " ")] \(l.text)"
        case .p, .row: return l.text
        }
    }
    static func write(_ ls: [Line]) -> String { ls.map { write($0) }.joined(separator: "\n") }

    public static func cells(_ row: String) -> [String] {
        var r = row
        if r.hasPrefix("| ") { r.removeFirst(2) }
        if r.hasSuffix(" |") { r.removeLast(2) }
        return r.components(separatedBy: " | ").map { $0 == "·" ? "" : $0.trimmingCharacters(in: .whitespaces) }
    }
    static func row(_ cells: [String]) -> Line {
        let c = cells.map { s -> String in
            let t = s.replacingOccurrences(of: "|", with: "/").trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? "·" : t
        }
        return Line(k: .row, text: "| " + c.joined(separator: " | ") + " |")
    }

    /// What to draw, from top to bottom. A folded heading hides everything up to the next one of its size or larger.
    public static func blocks(_ body: String) -> [Block] {
        var out: [Block] = []
        var count: [Int] = []
        var hideLevel = 0, head = -1
        func hideOne() {
            if case .heading(let big, let folded, let hidden) = out[head].what { out[head].what = .heading(big: big, folded: folded, hidden: hidden + 1) }
        }
        for (at, raw) in body.components(separatedBy: "\n").enumerated() {
            let l = line(raw)
            if l.isHead {
                let level = l.k == .h1 ? 1 : 2
                if head >= 0, level > hideLevel { hideOne(); continue }
                head = -1
                out.append(Block(at: at, what: .heading(big: l.k == .h1, folded: l.folded, hidden: 0), spans: spans(l.text)))
                if l.folded { head = out.count - 1; hideLevel = level }
                count = []
                continue
            }
            if head >= 0 { if l.k != .gap { hideOne() }; continue }
            if l.k == .num {
                while count.count < l.deep + 1 { count.append(0) }
                count = Array(count.prefix(l.deep + 1))
                count[l.deep] += 1
            } else if !l.isList || l.deep == 0 { count = [] }
            switch l.k {
            case .row:
                if let last = out.last, case .table(let h, var rows) = last.what {
                    rows.append(cells(raw))
                    out[out.count - 1].what = .table(head: h, rows: rows)
                } else { out.append(Block(at: at, what: .table(head: cells(raw), rows: []), spans: [])) }
            case .gap: out.append(Block(at: at, what: .gap, spans: []))
            case .dot, .dash, .num, .check:
                out.append(Block(at: at, what: .item(l.k, deep: l.deep, n: l.deep < count.count ? count[l.deep] : 0, on: l.on), spans: spans(l.text)))
            case .quote: out.append(Block(at: at, what: .quote, spans: spans(l.text)))
            case .mono: out.append(Block(at: at, what: .mono, spans: spans(l.text)))
            default: out.append(Block(at: at, what: .p, spans: spans(l.text)))
            }
        }
        return out
    }

    /// The note as plain text, for sharing and for looking through.
    public static func plain(_ body: String) -> String {
        var n: [Int] = []
        return body.components(separatedBy: "\n").map { raw -> String in
            let l = line(raw), t = bare(raw), pad = String(repeating: "  ", count: l.deep)
            if l.k == .num {
                while n.count < l.deep + 1 { n.append(0) }
                n = Array(n.prefix(l.deep + 1)); n[l.deep] += 1
                return "\(pad)\(n[l.deep]). \(t)"
            }
            if l.deep == 0 { n = [] }
            switch l.k {
            case .row: return cells(raw).filter { !$0.isEmpty }.joined(separator: ", ")
            case .dot: return "\(pad)• \(t)"
            case .dash: return "\(pad)– \(t)"
            case .check: return "\(pad)\(l.on ? "[x]" : "[ ]") \(t)"
            case .quote: return "“\(t)”"
            default: return t
            }
        }.joined(separator: "\n")
    }
    /// Every line's own words, with no marks and no gaps.
    public static func words(_ body: String) -> [String] {
        body.components(separatedBy: "\n").compactMap { raw in
            let l = line(raw)
            if l.k == .gap { return nil }
            return l.k == .row ? cells(raw).filter { !$0.isEmpty }.joined(separator: ", ") : bare(raw)
        }
    }

    // MARK: talking

    /// The columns were worked out by simple rules. A language model may do it better from what was really said.
    public struct Ask: Equatable, Sendable { public var columns: [String], lines: [String], rows: Int }
    public struct Change: Equatable, Sendable {
        public var body: String
        /// What happened, in a few words.
        public var note: String
        public var ask: Ask?
        public init(_ body: String, _ note: String, _ ask: Ask? = nil) { self.body = body; self.note = note; self.ask = ask }
    }

    static func cap(_ t: String) -> String { t.prefix(1).uppercased() + t.dropFirst() }
    static func tidy(_ t: String) -> String { Router.replace("^[,.:;\\s]+|[\\s,.;:]+$", in: t.trimmingCharacters(in: .whitespaces), with: "") }
    static func sentences(_ t: String) -> [String] {
        Router.replace("(?<=[.!?])\\s+", in: t, with: "\u{1}").components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    static func pieces(_ t: String, _ at: String) -> [String] { Router.replace(at, in: t, with: "\u{1}").components(separatedBy: "\u{1}") }
    static func short(_ t: String) -> String {
        let w = bare(t).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return w.count > 5 ? w.prefix(5).joined(separator: " ") + "…" : w.joined(separator: " ")
    }

    static let number: [String: Int] = {
        var d: [String: Int] = [:]
        for (i, w) in "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split(separator: " ").enumerated() { d[String(w)] = i }
        for (i, w) in "twenty thirty forty fifty".split(separator: " ").enumerated() { d[String(w)] = (i + 2) * 10 }
        return d
    }()
    static func value(_ t: String) -> Int? {
        let w = t.lowercased().split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
        guard (1...2).contains(w.count) else { return nil }
        if w.count == 1, w[0].count <= 2, let n = Int(w[0]) { return n }
        let v = w.compactMap { number[$0] }
        guard v.count == w.count else { return nil }
        if v.count == 1 { return v[0] }
        return v[0] >= 20 && v[1] < 10 ? v[0] + v[1] : nil
    }
    /// "one minute eleven" is 1:11, so a time looks like a time in a table.
    public static func clock(_ t: String) -> String {
        guard let m = Router.match("^(.+?) minutes?(?:,? (?:and )?(.+?))?(?: seconds?)?$", t.trimmingCharacters(in: .whitespaces)),
              let a = value(m[1]), let b = m[2].isEmpty ? 0 : value(m[2]), b < 60 else { return t }
        return "\(a):" + (b < 10 ? "0\(b)" : "\(b)")
    }

    /// What was said for one row, shared out over the columns. Full stops part the cells when there are enough of them, otherwise commas do.
    public static func cellsFrom(_ said: String, _ n: Int) -> [String] {
        let text = Router.replace("^(?:add|new row|add a row|and)[,:]?\\s+", in: said.trimmingCharacters(in: .whitespaces), with: "")
        let s = sentences(text).map(tidy)
        var parts = s.count >= n ? Array(s.prefix(n - 1)) + [s.dropFirst(n - 1).joined(separator: ". ")] : pieces(text, ",\\s*")
        if parts.count > n { parts = Array(parts.prefix(n - 1)) + [parts.dropFirst(n - 1).joined(separator: ", ")] }
        while parts.count < n { parts.append("") }
        return parts.enumerated().map { i, p in let c = clock(tidy(p)); return i > 0 ? cap(c) : c }
    }

    /// Things said together become separate lines: sentences, or the pieces between commas of a single one.
    static func split(_ text: String) -> [String] {
        let s = sentences(text).map(tidy).filter { !$0.isEmpty }
        if s.count > 1 { return s }
        return pieces(tidy(text), ",\\s*(?:and\\s+)?|\\s+and\\s+").map(tidy).filter { !$0.isEmpty }.map(cap)
    }

    /// The lines that "these" means: the last ones in a row that belong together.
    static func these(_ ls: [Line]) -> Range<Int>? {
        var to = ls.count
        while to > 0, ls[to - 1].k == .gap { to -= 1 }
        guard to > 0 else { return nil }
        let last = ls[to - 1]
        if last.isHead || last.k == .row { return nil }
        var from = to - 1
        while from > 0, ls[from - 1].k == last.k || (last.isList && ls[from - 1].isList) { from -= 1 }
        return from..<to
    }

    static let theseWords = "(?:these|those|this|that|them|it|the last (?:part|lines?|ones?))"
    static let that = "^(?:that|this|it|that (?:part|line|sentence|bit)|this (?:part|line)|the last (?:part|line|sentence|bit))$"
    static let listWords: [(String, Kind, String)] = [
        ("^(?:make|turn) \(theseWords) (?:into )?(?:a )?(?:check ?list|to-? ?do list|tick ?list)$", .check, "Made a checklist"),
        ("^(?:number \(theseWords)|(?:make|turn) \(theseWords) (?:into )?(?:a )?(?:numbers|numbered(?: list)?))$", .num, "Numbered them"),
        ("^(?:make|turn) \(theseWords) (?:into )?(?:a )?(?:points|bullets?(?: points)?|dots|(?:bulleted |bullet )?list)$", .dot, "Made them points"),
        ("^(?:make|turn) \(theseWords) (?:into )?dash(?:es|ed list)$", .dash, "Made them dashes"),
    ]
    static let looks: [(String, String, String)] = [
        ("^(?:make (.+?) (?:in )?bold|bold (.+))$", "**", "Made it bold"),
        ("^(?:make (.+?) (?:in )?italics?|italics? on (.+)|italici[sz]e (.+))$", "*", "Made it italic"),
        ("^(?:make (.+?) underlined|underline (.+))$", "__", "Underlined it"),
        ("^(?:make (.+?) crossed out|(?:cross|strike) (?:out|through) (.+)|cross (.+) out)$", "~~", "Crossed it out"),
        ("^(?:make (.+?) highlighted|highlight (.+))$", "==", "Highlighted that part"),
    ]

    /// Puts a mark around words that are already in the note, the last place they were written.
    static func mark(_ ls: inout [Line], _ target: String, _ m: String) -> Bool {
        let open = ls.indices.reversed().filter { ls[$0].k != .gap && ls[$0].k != .row }
        if Router.test(that, target) {
            guard let i = open.first else { return false }
            var s = sentences(ls[i].text)
            guard let last = s.popLast() else { return false }
            ls[i].text = (s + [m + last + m]).joined(separator: " ")
            return true
        }
        for words in [target, Router.replace("^(?:the|my|a|an) ", in: target, with: "")] {
            let find = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: words).replacingOccurrences(of: " ", with: "\\s+") + "(?![\\p{L}\\p{N}])"
            guard let re = try? NSRegularExpression(pattern: find, options: [.caseInsensitive]) else { continue }
            for i in open {
                let ns = ls[i].text as NSString
                guard let hit = re.matches(in: ls[i].text, range: NSRange(location: 0, length: ns.length)).last else { continue }
                ls[i].text = ns.replacingCharacters(in: hit.range, with: m + ns.substring(with: hit.range) + m)
                return true
            }
        }
        return false
    }

    static func heading(_ ls: [Line], _ name: String) -> Int? {
        func key(_ t: String) -> String {
            let k = Router.replace("[^\\p{L}\\p{N} ]", in: t.lowercased(), with: "")
            return Router.replace("^(?:the|my) ", in: k, with: "").trimmingCharacters(in: .whitespaces)
        }
        let q = key(name), any = Router.test(that, name)
        return ls.indices.reversed().first { i in ls[i].isHead && (any || (!q.isEmpty && key(bare(ls[i].text)).hasPrefix(q))) }
    }

    /// A spoken change to how the note looks, or nil when the words are simply to be written down. `titles`: the other notes, for links.
    public static func command(_ body: String, _ said: String, titles: [String] = []) -> Change? {
        var text = Router.replace("\\s+", in: said.trimmingCharacters(in: .whitespacesAndNewlines), with: " ")
        text = Router.replace("^(?:ok(?:ay)?|now|and|then|so|please|can you|could you)[, ]+", in: text, with: "")
        text = Router.replace(",? please$", in: Router.replace("[.!?,]+$", in: text, with: ""), with: "")
        let low = text.lowercased()
        var ls = lines(body)
        func done(_ note: String, _ ask: Ask? = nil) -> Change { Change(write(ls), note, ask) }

        // Headings. Without "new" it needs the pause after it, so "heading home now" is still only words.
        if let m = Router.match("^(?:(?:new|add a|add) )?(?:smaller|small|sub) ?-?heading[,:.]? (.+)$", text) ?? Router.match("^(?:(?:new|add a|add) heading[,:.]?|heading[,:.]) (.+)$", text) {
            let small = Router.test("^(?:(?:new|add a|add) )?(?:small|sub)", text)
            if let last = ls.last, last.k != .gap { ls.append(Line(k: .gap, text: "")) }
            ls.append(Line(k: small ? .h2 : .h1, text: cap(tidy(m[1]))))
            return done("New heading, \(short(m[1]))")
        }
        if let m = Router.match("^make (?:that|this|it|the last line) a (smaller |small |sub ?-?)?heading$", low) {
            guard let r = these(ls) else { return nil }
            ls[r.upperBound - 1] = Line(k: m[1].isEmpty ? .h1 : .h2, text: tidy(ls[r.upperBound - 1].text))
            return done("Made it a heading")
        }

        for (re, k, note) in listWords where Router.test(re, low) {
            guard let r = these(ls) else { return nil }
            let run = ls[r]
            if run.count == 1, let one = run.first, one.k == .p {
                ls.replaceSubrange(r, with: split(one.text).map { Line(k: k, text: $0) })
            } else {
                for i in r { ls[i].text = ls[i].k == .p ? tidy(ls[i].text) : ls[i].text; ls[i].k = k }
            }
            return done(note)
        }
        if Router.test("^(?:turn|make|put) (?:the|this|that) table (?:back )?(?:in)?to (?:text|lines|words)$", low) {
            guard let to = ls.lastIndex(where: { $0.k == .row }) else { return nil }
            var from = to
            while from > 0, ls[from - 1].k == .row { from -= 1 }
            let all = ls[from...to].map { cells($0.text) }
            let rows = all.dropFirst()
            ls.replaceSubrange(from...to, with: rows.map { Line(k: .p, text: $0.filter { !$0.isEmpty }.joined(separator: ", ")) })
            return done("Back to lines")
        }
        if let m = Router.match("^(?:put|turn|make) \(theseWords) (?:in|into|in to|as)? ?(?:a )?table[.,:]?(?: with(?: the columns?)?| columns?)?[.,:]? ?(.*)$", text) {
            guard let r = these(ls) else { return nil }
            let run = Array(ls[r])
            let said = run.count == 1 ? sentences(run[0].text).map(tidy) : run.map { tidy(bare(write($0))) }
            let named = m[1].isEmpty ? [] : pieces(m[1], ",\\s*(?:and\\s+)?|\\s+and\\s+").map(tidy).filter { !$0.isEmpty }.map(cap)
            let most = said.map { pieces($0, ",\\s*").count }.max() ?? 2
            let n = max(2, min(5, named.isEmpty ? most : named.count))
            let head = (0..<n).map { $0 < named.count ? named[$0] : "" }
            ls.replaceSubrange(r, with: [row(head)] + said.map { row(cellsFrom($0, n)) })
            return done("Made a table", Ask(columns: named, lines: said, rows: said.count))
        }
        if Router.test("^(?:delete|remove) the last row$", low) {
            guard ls.count > 1, ls[ls.count - 1].k == .row, ls[ls.count - 2].k == .row else { return nil }
            ls.removeLast()
            return done("Removed the last row")
        }

        if Router.test("^(?:quote (?:that|this|it)|(?:make|put) (?:that|this|it) (?:a |in )?quotes?)$", low) {
            guard let r = these(ls) else { return nil }
            let i = r.upperBound - 1
            let s = sentences(ls[i].text)
            // Only the last sentence, when it is part of a longer paragraph.
            if ls[i].k == .p, s.count > 1 {
                ls[i].text = s.dropLast().joined(separator: " ")
                ls.insert(Line(k: .quote, text: s[s.count - 1]), at: r.upperBound)
            } else { ls[i].k = .quote; ls[i].deep = 0 }
            return done("Made it a quote")
        }
        if Router.test("^(?:make (?:that|this|it) (?:typewriter(?: letters)?|monospaced?|code)|typewriter (?:that|this))$", low) {
            guard let r = these(ls) else { return nil }
            ls[r.upperBound - 1] = Line(k: .mono, text: bare(ls[r.upperBound - 1].text))
            return done("In typewriter letters")
        }
        if let m = Router.match("^move (?:that|this|it) (in|out)$", low) {
            guard var l = ls.last, l.isList else { return nil }
            // One step in, a point becomes a dash, as Apple Notes has it.
            l.deep = max(0, min(3, l.deep + (m[1] == "in" ? 1 : -1)))
            if l.k == .dot, l.deep > 0 { l.k = .dash } else if l.k == .dash, l.deep == 0 { l.k = .dot }
            ls[ls.count - 1] = l
            return done(m[1] == "in" ? "Moved it in" : "Moved it out")
        }

        if let m = Router.match("^(fold|unfold|collapse|close up|open up|expand)(?: up| away)? (.+)$", low) {
            guard let i = heading(ls, m[2]) else { return nil }
            let shut = m[1] == "fold" || m[1] == "collapse" || m[1] == "close up"
            ls[i].folded = shut
            return done("\(shut ? "Folded" : "Opened") \(short(ls[i].text))")
        }

        if let m = Router.match("^(?:tick|check|untick|uncheck)(?: off)? (.+)$", low), ls.contains(where: { $0.k == .check }) {
            let on = !low.hasPrefix("un"), q = Router.replace("^(?:the|my) ", in: m[1], with: ""), any = Router.test(that, m[1])
            guard let i = ls.firstIndex(where: { $0.k == .check && (any ? $0.on != on : bare($0.text).lowercased().contains(q)) }) else { return nil }
            ls[i].on = on
            return done("\(on ? "Ticked" : "Unticked") \(short(ls[i].text))")
        }

        if let m = Router.match("^(?:add a |put a )?link to (.+)$", low) {
            let q = Router.replace("^(?:the|my) ", in: m[1], with: "")
            guard let t = titles.first(where: { $0.lowercased() == q }) ?? titles.first(where: { $0.lowercased().hasPrefix(q) }) else { return nil }
            if let l = ls.last, l.k != .gap, l.k != .row { ls[ls.count - 1].text += " [[\(t)]]" } else { ls.append(Line(k: .p, text: "[[\(t)]]")) }
            return done("Linked to \(short(t))")
        }

        for (re, sign, note) in looks {
            guard let m = Router.match(re, low) else { continue }
            let target = (m.dropFirst().first { !$0.isEmpty } ?? "").trimmingCharacters(in: .whitespaces)
            if target.isEmpty || Router.test("^(?:of|is|was|the way)\\b", target) { return nil }
            if mark(&ls, target, sign) { return done(note) }
            // Clearly an order, but the words are not here. A longer one was meant to be written down.
            return target.split(separator: " ").count <= 3 && !ls.isEmpty ? Change(body, "“\(target)” is not in this note") : nil
        }
        return nil
    }

    /// Plain talk goes on from where the note ends: another point, another row, or the same paragraph.
    public static func goOn(_ body: String, _ said: String) -> Change {
        let t = said.trimmingCharacters(in: .whitespacesAndNewlines)
        let ls = lines(body)
        let s = cap(Router.test("[.!?…:]$", t) ? t : t + ".")
        guard let last = ls.last, last.k != .gap else { return Change(body + s, "Added") }
        if last.k == .row {
            var from = ls.count - 1
            while from > 0, ls[from - 1].k == .row { from -= 1 }
            let head = cells(ls[from].text), c = cellsFrom(t, head.count)
            let name = short(c[0])
            // Something for every column: it was said clearly, and nobody else needs to look at it.
            if c.allSatisfy({ !$0.isEmpty }) { return Change(body + "\n" + row(c).text, "Added \(name)") }
            return Change(body + "\n" + row(c).text, "Added \(name.isEmpty ? "a row" : name)", Ask(columns: head, lines: [Router.replace("^add[,:]?\\s+", in: t, with: "")], rows: 1))
        }
        if last.isList {
            let parts = split(Router.replace("^(?:add|and)[,:]?\\s+", in: t, with: "")).map(cap)
            let new = parts.map { p -> String in var l = last; l.on = false; l.text = p; return write(l) }
            return Change(([body] + new).joined(separator: "\n"), "Added \(parts.count > 2 ? "\(parts.count) lines" : parts.joined(separator: " and "))")
        }
        if last.k != .p { return Change(body + "\n" + s, "Added") }
        return Change(body + " " + s, "Added")
    }

    /// True when words for a list can only be about how it looks: "new heading, food", "put these in a table". Said to a list, a comma alone would make two things of it.
    public static func aboutLooks(_ said: String) -> Bool {
        var low = said.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        low = Router.replace("^(?:ok(?:ay)?|now|and|then|so|please|can you|could you)[, ]+", in: low, with: "")
        low = Router.replace("[.!?,]+$", in: low, with: "")
        return Router.test("^(?:(?:new|add a|add) )?(?:smaller |small |sub ?-?)?heading[,:.] ?\\S|^(?:new|add a) (?:smaller |small |sub ?-?)?heading\\b|^(?:make|turn|put|number) (?:these|those|this|that|them|it)\\b.*\\b(?:table|check ?list|numbers?|numbered(?: list)?|points|bullets?|dash(?:es|ed list)|heading)\\b|^number (?:these|those|them)$", low)
    }

    /// The rows at the end, or the whole table, written again from what the model made of the same words. A row that already has something in every column stays as it is.
    public static func refine(_ body: String, columns: [String], rows: [[String]], replace: Int) -> String? {
        var ls = lines(body)
        guard let end = ls.lastIndex(where: { $0.k == .row }) else { return nil }
        let to = end + 1
        var from = end
        while from > 0, ls[from - 1].k == .row { from -= 1 }
        guard to - from >= replace + 1, !rows.isEmpty, rows.count == replace else { return nil }
        let was = cells(ls[from].text), head = was.contains { !$0.isEmpty } ? was : columns.map(cap)
        guard !head.isEmpty, rows.allSatisfy({ $0.count == head.count }) else { return nil }
        let old = ls[(from + 1)..<(to - replace)].map { l -> [String] in
            var c = cells(l.text)
            while c.count < head.count { c.append("") }
            return Array(c.prefix(head.count))
        }
        let new = rows.enumerated().map { k, r -> [String] in
            let mine = cells(ls[to - replace + k].text)
            if mine.count == head.count, mine.allSatisfy({ !$0.isEmpty }) { return mine }
            return r.enumerated().map { i, c in let t = c.trimmingCharacters(in: .whitespaces); return i > 0 ? cap(t) : t } }
        ls.replaceSubrange(from..<to, with: ([head] + old + new).map { row($0) })
        return write(ls)
    }

    /// A tap on a round tick, or on the arrow of a heading. `at` is the line.
    public static func touch(_ body: String, _ at: Int) -> Change? {
        var ls = lines(body)
        guard ls.indices.contains(at) else { return nil }
        if ls[at].k == .check { ls[at].on.toggle(); return Change(write(ls), "\(ls[at].on ? "Ticked" : "Unticked") \(short(ls[at].text))") }
        if ls[at].isHead { ls[at].folded.toggle(); return Change(write(ls), "\(ls[at].folded ? "Folded" : "Opened") \(short(ls[at].text))") }
        return nil
    }

    /// "In my TTG notes, add hey now, one minute eleven": the note that is meant, and what goes in it.
    public static func addTo(_ said: String) -> [(name: String, text: String)] {
        let t = Router.replace("\\s+", in: said.trimmingCharacters(in: .whitespacesAndNewlines), with: " ")
        var out: [(name: String, text: String)] = []
        if let m = Router.match("^(?:in|on|to|under|inside) (?:my |the |our )?(.+?)[,.:]? (?:add|put|write|note)(?: down| that)?[,.:]? (.+)$", t) { out.append((m[1], m[2])) }
        // "Add" is easily heard as "at" or "and", or not at all. The pause after the name says the same thing, and the name still has to be a note's.
        else if let m = Router.match("^(?:in|on|to|under|inside) (?:my |the |our )(.+?)[,.:] (?:(?:at|and|had|ad)[,.:]? )?(.+)$", t) { out.append((m[1], m[2])) }
        if let m = Router.match("^(?:add|put|write|note)(?: down)?[,:]? (.+) (?:to|in|into|on|under) (?:my |the |our )(.+)$", Router.replace("[.!?]+$", in: t, with: "")) { out.append((m[2], m[1])) }
        return out
    }
    /// The name of a note somebody has begun to say something for, before the rest has been said.
    public static func begun(_ said: String) -> String? { Router.match("^(?:in|to|on) (?:my |the )(.+?)(?:[,.:]|$)", said)?[1] }

    /// Which of these titles is meant by a spoken name. "TTG" finds "TTG notes", but half a name finds nothing.
    public static func title(_ spoken: String, in titles: [String]) -> String? {
        func plain(_ t: String) -> String { Router.replace("\\s+", in: Router.replace("[^\\p{L}\\p{N} ]", in: t.lowercased(), with: ""), with: " ").trimmingCharacters(in: .whitespaces) }
        func short(_ t: String) -> String { Router.replace(" (?:notes?|list)$", in: t, with: "") }
        let q = plain(spoken)
        if q.isEmpty || Router.test("^(?:it|this|that|the|list|note|notes|shopping|top|bottom|end)$", q) { return nil }
        return titles.first { plain($0) == q } ?? titles.first { short(plain($0)) == short(q) }
    }
}

/// Titles are short: at most five words and 32 letters. The same rules as title.ts.
public enum Titles {
    static let mostWords = 5, most = 32
    static let dangling: Set<String> = Set("a an and at but by for from in into is my of on or so than that the then to was with your".split(separator: " ").map(String.init))
    static let filler = "^(?:(?:ok(?:ay)?|so|um+|uh+|er+|well|right|yeah|and|then|also|like|you know|i mean|i think|i guess|note to self|remember(?: to| that)?|don['’]t forget(?: to| that)?|i (?:need|want|have) to|we (?:need|want|have) to)[,.]?\\s+)+"
    static let food: Set<String> = ["Produce", "Dairy & eggs", "Bakery", "Meat & fish", "Pantry", "Beverages", "Frozen"]

    /// Whatever a model answered, made into something that fits. Empty when there is nothing usable in it.
    public static func clean(_ raw: String) -> String {
        var t = raw.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        t = Router.replace("^(?:title|name)\\s*:\\s*", in: t, with: "")
        t = Router.replace("[*_#`~=|\\[\\]]", in: t, with: "")
        t = Router.replace("^[\"'“”‘’]+|[\"'“”‘’]+$", in: t, with: "")
        t = Router.replace("\\s+", in: t, with: " ").trimmingCharacters(in: .whitespaces)
        var w = t.split(separator: " ").prefix(mostWords).map(String.init)
        while w.count > 1, w.joined(separator: " ").count > most || dangling.contains(w[w.count - 1].lowercased().filter(\.isLetter)) { w.removeLast() }
        return Format.cap(Router.replace("[\\s.,;:!?…-]+$", in: String(w.joined(separator: " ").prefix(most + 8)), with: ""))
    }

    /// A title without any model: what a list is mostly made of, or how the note begins.
    public static func quick(items: [String], lines: [String]) -> String {
        if !items.isEmpty {
            let n = items.filter { food.contains(Sections.sectionFor($0)) }.count
            if items.count >= 3, n * 10 >= items.count * 6 { return "Groceries" }
            if items.count == 1 { return clean(items[0]) }
            if items.count == 2, (items[0] + items[1]).count < most - 5 { return Format.cap("\(items[0]) and \(items[1].lowercased())") }
            return "\(clean(items[0])) and \(items.count - 1) more"
        }
        let first = Router.replace(filler, in: lines.first ?? "", with: "")
        // The first few words up to a pause, when there is one early on.
        let start = Format.pieces(first, "[,.;:!?]").first ?? ""
        return clean(start.components(separatedBy: " ").count >= 2 ? start : first)
    }
}
