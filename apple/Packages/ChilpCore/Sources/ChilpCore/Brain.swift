import Foundation

/// The cloud brain. It is shown the screen, the open note, what was last touched and the titles of the notes, and answers with a
/// short list of actions. It never writes a note itself: the app carries the actions out and can take every one of them back.
/// The same rules as brain.ts. The wording of `describe` is part of what was tested: change both, and run the test again.
public struct Act: Equatable, Sendable {
    public var does: String
    public var note: String?, stack: String?, to: String?, query: String?, kind: String?, title: String?, name: String?
    public var items: [String]?, text: String?, columns: [String]?, rows: [[String]]?, cells: [String]?, which: String?
    public var from: String?, item: String?, qty: String?, on: Bool?, question: String?
    public init(_ does: String, _ set: (inout Act) -> Void = { _ in }) { self.does = does; set(&self) }
}

public enum Brain {
    public struct Touched: Equatable, Sendable {
        public var title: String, items: [String], row: Bool, text: String
        public init(title: String, items: [String] = [], row: Bool = false, text: String = "") { self.title = title; self.items = items; self.row = row; self.text = text }
    }
    public struct Seen: Sendable {
        public var screen: String, open: Page?, touched: Touched?, said = "", found: [String] = [], stacks: [String], notes: [Page]
        public init(screen: String, open: Page? = nil, touched: Touched? = nil, said: String = "", found: [String] = [], stacks: [String], notes: [Page]) {
            self.screen = screen; self.open = open; self.touched = touched; self.said = said; self.found = found; self.stacks = stacks; self.notes = notes
        }
    }

    static let mostItems = 120, mostText = 1400, mostNotes = 80, mostStacks = 60

    static func table(_ body: String) -> (head: [String], rows: [[String]])? {
        guard let last = Format.blocks(body).last(where: { $0.what != .gap }), case .table(let h, let r) = last.what else { return nil }
        return (h, r)
    }
    /// "table" when the note ends in one, so that rows can be added to it.
    public static func kind(_ kind: String, _ body: String) -> String { kind == "text" && table(body) != nil ? "table" : kind }

    static func inside(_ n: Page) -> String {
        if n.kind == "list" {
            let rows = n.list.items.prefix(mostItems).enumerated().map { k, i in "\(k + 1). \(i.checked ? "[x]" : "[ ]") \(i.name)" + (i.qty.map { " (\($0))" } ?? "") }
            return "list" + (n.list.grouped ? ", sorted" : "") + "\n" + (rows.isEmpty ? "(empty)" : rows.joined(separator: "\n"))
        }
        if n.kind == "text", let t = table(n.body) {
            let from = max(0, t.rows.count - 40)
            let rows = t.rows.enumerated().dropFirst(from).map { "\($0 + 1). " + $1.joined(separator: " | ") }
            let head = t.head.filter { !$0.isEmpty }.joined(separator: " / ")
            return "table, columns \(head.isEmpty ? "(none)" : head)\n" + (rows.isEmpty ? "(empty)" : rows.joined(separator: "\n"))
        }
        let words = (n.kind == "poem" ? n.body : Format.plain(n.body)).trimmingCharacters(in: .whitespacesAndNewlines)
        // The end of a long note is what somebody is talking about.
        return n.kind + "\n" + (words.count > mostText ? "… " + words.suffix(mostText) : words.isEmpty ? "(empty)" : words)
    }

    public static func describe(_ w: Seen) -> String {
        var out = ["SCREEN: " + (w.open.map { "note \"\($0.title)\"" + ($0.stack.isEmpty ? "" : " in stack \($0.stack)") + ($0.pinned ? ", pinned" : "") } ?? w.screen)]
        if let n = w.open { out.append("OPEN NOTE (\(inside(n)))") }
        var last = "nothing yet"
        if let t = w.touched {
            last = (!t.items.isEmpty ? t.items.joined(separator: ", ") + " in " : t.row ? "the last row of " : !t.text.isEmpty ? "\"\(t.text.prefix(80))\" in " : "") + "\"\(t.title)\""
        }
        out.append("LAST TOUCHED: " + last)
        if !w.said.isEmpty { out.append("LAST SAID: " + w.said.prefix(300)) }
        if !w.found.isEmpty { out.append("FOUND: " + w.found.prefix(5).joined(separator: "; ")) }
        out.append("STACKS: " + w.stacks.prefix(mostStacks).joined(separator: ", "))
        out.append("NOTES, newest first: " + w.notes.prefix(mostNotes).map { "\($0.title) (\(kind($0.kind, $0.body)), \($0.stack))" }.joined(separator: "; "))
        return out.joined(separator: "\n")
    }

    // MARK: answers

    /// Whatever came back, made into actions with the right kinds of values. Anything else in it is dropped.
    public static func parse(_ data: Data) -> [Act] {
        let any = try? JSONSerialization.jsonObject(with: data)
        guard let all = (any as? [Any]) ?? ((any as? [String: Any])?["actions"] as? [Any]) else { return [] }
        func text(_ v: Any?) -> String? {
            let t: String
            if let s = v as? String { t = s } else if let n = v as? NSNumber, !isBool(n) { t = n.stringValue } else { return nil }
            let cut = t.trimmingCharacters(in: .whitespacesAndNewlines)
            return cut.isEmpty || cut == "<UNKNOWN>" ? nil : cut
        }
        func words(_ v: Any?) -> [String]? { let w = (v as? [Any])?.compactMap { text($0) } ?? []; return w.isEmpty ? nil : w }
        func row(_ v: Any?) -> [String]? { (v as? [Any])?.map { text($0) ?? "" } }
        return all.prefix(12).compactMap { a -> Act? in
            guard let a = a as? [String: Any], let does = a["do"] as? String else { return nil }
            return Act(does) {
                $0.note = text(a["note"]); $0.stack = text(a["stack"]); $0.to = text(a["to"]); $0.query = text(a["query"])
                $0.kind = text(a["kind"]); $0.title = text(a["title"]); $0.name = text(a["name"]); $0.text = text(a["text"])
                $0.which = text(a["which"]); $0.from = text(a["from"]); $0.item = text(a["item"]); $0.qty = text(a["qty"]); $0.question = text(a["question"])
                if let n = a["on"] as? NSNumber, isBool(n) { $0.on = n.boolValue }
                $0.items = words(a["items"]); $0.columns = words(a["columns"])
                $0.cells = row(a["cells"]); $0.rows = (a["rows"] as? [Any])?.compactMap { row($0) }
                // One thing given as "item" is the same as a list of one.
                if ["add", "tick", "untick", "remove"].contains(does), $0.items == nil, let i = $0.item { $0.items = [i] }
            }
        }
    }
    private static func isBool(_ n: NSNumber) -> Bool { String(cString: n.objCType) == "c" || String(cString: n.objCType) == "B" }

    static func plain(_ s: String) -> [String] {
        Router.replace("['’]", in: s.lowercased(), with: "").split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            .filter { !["um", "uh", "er", "so", "okay", "please", "and", "the", "a", "an"].contains($0) }
    }
    /// The person's own words, whenever the model only copied them out. Its version is used when it left something out on purpose, as after "no, I mean".
    public static func ownWords(_ said: String, _ text: String) -> String {
        let x = plain(said), y = plain(text)
        if y.isEmpty { return said }
        var bag: [String: Int] = [:]
        for t in y { bag[t, default: 0] += 1 }
        var hit = 0
        for t in x where (bag[t] ?? 0) > 0 { bag[t]! -= 1; hit += 1 }
        return Double(hit) / Double(max(1, x.count)) >= 0.8 && Double(hit) / Double(y.count) >= 0.8 ? said : text
    }

    static let order = "^(?:(?:ok(?:ay)?|so|please|now|and|then|oh|no|wait|hey|abeg|can you|could you|help me)[,.]? )*(?:delete|remove|erase|scratch|scrap|undo|take|move|put|send|call|name|rename|title|pin|unpin|open|close|go|find|search|look|show|new|make|start|create|stop|clear|change|turn|sort|add|tick|untick|cross|bring)\\b"

    /// Should this phrase go to the cloud brain at all? Long talk is writing, and it stays exactly as it was said.
    /// In a text note or a poem that is true of any longer phrase that does not begin like an order.
    public static func needed(_ said: String, open: String?) -> Bool {
        let n = said.split(whereSeparator: { $0.isWhitespace }).count
        if n == 0 || n > 60 || said.count > 600 { return false }
        if let open, open != "list", n > 12 { return Router.test(order, said.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return true
    }

    /// The person puts right what they were saying: "six eggs, actually make it a dozen".
    public static func mended(_ t: String) -> Bool { Router.test("\\b(?:no|nope|sorry|actually|i mean|not|instead|rather|wait|except|without)\\b", t) }

    public enum Plain: Sendable { case home, back, undo }
    /// The things that are always said the same way. They are done at once, with no need to ask anybody.
    public static func plainOrder(_ said: String) -> Plain? {
        var s = Router.replace("[.!?,]+$", in: said.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), with: "")
        s = Router.replace(",? please$", in: Router.replace("^(?:ok(?:ay)?|please|now)[, ]+", in: s, with: ""), with: "")
        if Router.test("^(?:(?:go|take me) )?(?:back )?home$", s) { return .home }
        if Router.test("^(?:go )?back$", s) { return .back }
        return Router.test("^(?:undo|undo (?:that|it|this)|take (?:that|it) back)$", s) ? .undo : nil
    }

    /// "Call this rent", "rename it to slow start": the name the person gives the open note. "Call it a day" and "call this number" are only words.
    public static func givenName(_ said: String) -> String? {
        var s = Router.replace("[.!?,]+$", in: said.trimmingCharacters(in: .whitespacesAndNewlines), with: "")
        s = Router.replace(",? please$", in: Router.replace("^(?:ok(?:ay)?|please|now|and|then|can you)[, ]+", in: s, with: ""), with: "")
        guard let m = Router.match("^(?:rename|name|title) (?:this|that|it)(?: note| node| list| poem| one)?(?: to| as)? (.+)$", s) ?? Router.match("^call (?:this|it|that)(?: note| node| list| poem| one)? (.+)$", s),
              !m[1].lowercased().hasPrefix("and "),
              m[1].split(whereSeparator: { $0.isWhitespace }).count <= 6 else { return nil }
        let words = "^(?:a (?:day|night)|quits|off|even|back|again|in|out|up|number|guy|man|woman|person|lady|boy|girl|place|shop|company|client|people|today|tomorrow|now|later)\\b"
        return s.lowercased().hasPrefix("call ") && Router.test(words, m[1]) ? nil : m[1]
    }

    static let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"]
    static let cardinals = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
    static func number(_ t: String) -> Int {
        let w = Router.replace("(?<=\\d)(?:st|nd|rd|th)$", in: t, with: "")
        if let n = Int(w) { return n }
        return (ordinals.firstIndex(of: w) ?? cardinals.firstIndex(of: w) ?? -1) + 1
    }
    /// "Remove the last two", "tick number three": counting is done here, because a language model miscounts. The rows that are meant, by name.
    public static func counted(_ said: String, _ names: [String]) -> Act? {
        var s = Router.replace("[.!?,]+$", in: said.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), with: "")
        s = Router.replace(",? please$", in: Router.replace("^(?:ok(?:ay)?|please|now|and|then|can you)[, ]+", in: s, with: ""), with: "")
        guard let m = Router.match("^(tick|check|cross|mark|untick|uncheck|remove|delete|take|scratch)(?: off| out)? (?:the |my )?(.+?)(?: (?:off|out))?(?: (?:on|from|off|in|of) (?:the|this|my) list)?$", s) else { return nil }
        let ord = ordinals.joined(separator: "|"), car = cardinals.joined(separator: "|")
        var from = -1, to = -1
        if let k = Router.match("^(first|top|last|bottom)(?: (\(car)|\\d+))?(?: (?:items?|ones?|things?|lines?))?(?: listed)?$", m[2]) {
            let c = k[2].isEmpty ? 1 : number(k[2])
            if c > names.count { return nil }
            (from, to) = k[1] == "first" || k[1] == "top" ? (0, c) : (names.count - c, names.count)
        } else if let k = Router.match("^(?:item|number|line|thing)(?: number)? (\(ord)|\(car)|\\d+(?:st|nd|rd|th)?)$", m[2]) ?? Router.match("^(\(ord)|\\d+(?:st|nd|rd|th)) (?:item|one|thing|line)$", m[2]) {
            from = number(k[1]) - 1; to = from + 1
        }
        if from < 0 || to > names.count || from >= to { return nil }
        let does = m[1].hasPrefix("un") ? "untick" : ["remove", "delete", "take", "scratch"].contains(m[1]) || (m[1] == "cross" && Router.test(" out\\b", s)) ? "remove" : "tick"
        return Act(does) { $0.items = Array(names[from..<to]) }
    }
}

// MARK: a table inside a note

extension Format {
    static func lastTable(_ ls: [String]) -> Range<Int>? {
        var to = ls.count
        while to > 0, !ls[to - 1].hasPrefix("| ") { to -= 1 }
        if to == 0 { return nil }
        var from = to - 1
        while from > 0, ls[from - 1].hasPrefix("| ") { from -= 1 }
        return from..<to
    }

    /// One more row, with as many cells as there are columns. Nil when the note has no table.
    public static func addRow(_ body: String, _ given: [String]) -> String? {
        var ls = body.components(separatedBy: "\n")
        guard let at = lastTable(ls), given.contains(where: { !$0.isEmpty }) else { return nil }
        let n = cells(ls[at.lowerBound]).count
        let own = given.count > n ? Array(given.prefix(n - 1)) + [given.dropFirst(n - 1).filter { !$0.isEmpty }.joined(separator: ", ")] : given + Array(repeating: "", count: n - given.count)
        ls.insert(row(own).text, at: at.upperBound)
        return ls.joined(separator: "\n")
    }

    /// Takes a row out: by its number, or the last one.
    public static func dropRow(_ body: String, _ which: String?) -> (body: String, row: String)? {
        var ls = body.components(separatedBy: "\n")
        guard let at = lastTable(ls), let n = which == nil || which == "last" ? at.count - 1 : Int(which!), n >= 1, n < at.count else { return nil }
        let gone = ls.remove(at: at.lowerBound + n)
        return (ls.joined(separator: "\n"), cells(gone).first { !$0.isEmpty } ?? "a row")
    }

    /// A new table as the text of a note. Rows are made as wide as the head.
    public static func newTable(_ columns: [String], _ rows: [[String]]) -> String {
        let n = max(2, min(6, columns.isEmpty ? rows.map(\.count).max() ?? 0 : columns.count))
        func fit(_ r: [String]) -> [String] { (0..<n).map { i in cap(i == n - 1 ? r.dropFirst(i).filter { !$0.isEmpty }.joined(separator: ", ") : i < r.count ? r[i] : "") } }
        return ([fit(columns)] + rows.filter { $0.contains { !$0.isEmpty } }.map(fit)).map { row($0).text }.joined(separator: "\n")
    }

    /// Is there something for every column of the note's table in these words?
    public static func fills(_ body: String, _ said: String) -> Bool {
        guard let t = Brain.table(body) else { return true }
        return cellsFrom(said, t.head.count).allSatisfy { !$0.isEmpty }
    }

    /// The last sentence goes, or the whole last line when it is a point, a row or a line of a poem.
    public static func withoutLast(_ body: String, poem: Bool) -> String {
        var all = Router.replace("\\s+$", in: body, with: "").components(separatedBy: "\n")
        let last = all.popLast() ?? ""
        let marked = Router.test("^(?:\\| |#|> |` |\\s*(?:\\* |- |1\\. |\\[))", last)
        let rest = poem || marked ? [] : Array(sentences(last).dropLast())
        if !rest.isEmpty { all.append(rest.joined(separator: " ")) }
        return Router.replace("\\s+$", in: all.joined(separator: "\n"), with: "")
    }
}
