import Foundation

/// One note, as the rules see it.
public struct Page: Equatable, Sendable {
    public var id: String, title: String, stack: String, kind: String, body: String, list: ListState, pinned: Bool
    /// The person gave it its title.
    public var mine: Bool
    public init(id: String = Item.newId(), title: String, stack: String, kind: String = "list", body: String = "", list: ListState = ListState(title: ""), pinned: Bool = false, mine: Bool = false) {
        self.id = id; self.title = title; self.stack = stack; self.kind = kind; self.body = body; self.list = list; self.pinned = pinned; self.mine = mine
    }
    public var written: Bool { kind != "list" }
}

public enum Place: Equatable, Sendable { case note(String), stack(String), stacks, recent, search, shelf(String), shelves }

/// Everything a spoken request can change, away from any screen, so that carrying it out can be tested. The app copies its notes in,
/// and copies back what is different. The same rules as think.ts.
public struct Book: Sendable {
    /// Newest first.
    public var pages: [Page]
    /// Newest first.
    public var stacks: [String]
    public var path: [Place]
    public var lists: [String: [ListState]] = [:], bodies: [String: [String]] = [:]
    /// Where new notes go, and whether new lists are sorted.
    /// Where a new note goes when no stack is in view. Empty: on its own.
    public var home = "", sorted = false
    /// What was done to stacks, in order.
    public enum StackChange: Equatable, Sendable { case made(String), gone(String), renamed(String, String) }
    public var stackChanges: [StackChange] = []
    public var query: String?
    /// The columns of these were worked out by simple rules, and a language model may do it better.
    public var asks: [String: Format.Change] = [:]

    public init(pages: [Page], stacks: [String], path: [Place] = []) { self.pages = pages; self.stacks = stacks; self.path = path }

    public struct Outcome: Equatable, Sendable {
        public var ok = false
        /// What happened, or why it did not, in a few words.
        public var note = ""
        /// Can be taken back.
        public var changed = false
        /// A question for the person.
        public var ask: String?
        /// The note that was made or added to, and whether it is new.
        public var target: String?, made = false
        /// The page has moved: something was opened, or looked for.
        public var moved = false
        /// Nothing in the answer could be used.
        public var empty = true
        /// What was last added, ticked or written, and where.
        public var touched: Touch?
        /// It only made a note, which is there to see.
        public var plain = false
        public init() {}
    }
    public struct Touch: Equatable, Sendable {
        public var id: String, items: [String] = [], row = false, text = ""
        public init(id: String, items: [String] = [], row: Bool = false, text: String = "") { self.id = id; self.items = items; self.row = row; self.text = text }
    }

    public var open: Page? { if case .note(let id)? = path.last { return pages.first { $0.id == id } }; return nil }
    var currentStack: String? { if case .stack(let s)? = path.last { return s }; return open?.stack }
    private func at(_ id: String) -> Int? { pages.firstIndex { $0.id == id } }

    /// A note by the name the brain gave. Before anything is taken away the name has to fit one note and no other.
    func named(_ title: String?, sure: Bool = false) -> Page? {
        guard let title else { return open }
        func key(_ t: String) -> String { let k = Fuzzy.tokens(t).joined(separator: " "); return k.isEmpty ? t.lowercased().trimmingCharacters(in: .whitespaces) : k }
        if let n = pages.first(where: { $0.title.lowercased() == title.lowercased() }) ?? pages.first(where: { key($0.title) == key(title) }) { return n }
        if sure { let near = pages.filter { key($0.title).contains(key(title)) }; return near.count == 1 ? near[0] : nil }
        guard let t = AppCommands.resolve(title, in: pages.map(\.title)) else { return nil }
        return pages.first { $0.title == t }
    }

    mutating func write(_ id: String, _ c: Format.Change) {
        guard let i = at(id) else { return }
        if c.body != pages[i].body {
            bodies[id] = Array(((bodies[id] ?? []) + [pages[i].body]).suffix(50))
            pages[i].body = c.body
        }
        if c.ask != nil { asks[id] = c }
    }
    /// Words that go on from where a written note ends, exactly as they are.
    mutating func jot(_ id: String, _ text: String) -> String {
        guard let i = at(id) else { return "" }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines), body = pages[i].body
        let c = pages[i].kind == "poem" ? Format.Change(body.isEmpty || body.hasSuffix("\n\n") ? body + t : body + "\n" + t, "Added “\(t)”") : Format.goOn(body, t)
        write(id, c)
        return c.note
    }
    /// Changes to a list. What was done, or why not.
    mutating func work(_ id: String, _ ops: [Op]) -> (ok: Bool, note: String) {
        guard let i = at(id) else { return (false, "") }
        let r = Ops.apply(ops, to: pages[i].list, history: lists[id] ?? [])
        if r.applied.isEmpty { return (false, r.rejected.map(\.reason).joined(separator: "; ")) }
        lists[id] = r.history; pages[i].list = r.state
        return (true, r.applied.compactMap { Ops.told($0) }.last ?? "")
    }
    mutating func stack(for name: String) -> String {
        if let s = AppCommands.resolve(Router.replace("\\s+stack$", in: name, with: ""), in: stacks) { return s }
        return makeStack(name)
    }
    @discardableResult
    mutating func makeStack(_ name: String) -> String {
        let n = Format.cap(name.trimmingCharacters(in: .whitespaces))
        if let s = stacks.first(where: { $0.lowercased() == n.lowercased() }) { return s }
        stacks.insert(n, at: 0); stackChanges.append(.made(n))
        return n
    }

    /// Does what the brain answered. `quiet`: said into the New note button, so a new note is not opened here but handed over to.
    /// `undo` is the app's own Undo, which can reach further back than this request.
    public mutating func carryOut(_ acts: [Act], said: String, quiet: Bool = false, undo: (inout Book) -> Bool = { _ in false }) -> Outcome {
        var out = Outcome(), problems: [String] = []
        func missing(_ a: Act) { problems.append(a.note.map { "Nothing called “\($0)”" } ?? "Open a note first") }
        func did(_ note: String, _ id: String? = nil) { out.ok = true; if !note.isEmpty { out.note = note }; if let id { out.target = id } }
        func start(_ title: String, _ kind: String, in b: inout Book) -> Page {
            let n = Page(title: Format.cap(title), stack: b.currentStack ?? b.home, kind: kind, list: ListState(title: Format.cap(title), grouped: kind == "list" && b.sorted), mine: true)
            b.pages.insert(n, at: 0); out.made = true
            if !quiet { b.path = b.path.filter { if case .note = $0 { return false }; return true } + [.note(n.id)]; out.moved = true }
            return n
        }

        // Taking back comes before anything new, and is a step of its own.
        var rest = acts[...]
        while rest.first?.does == "undo" {
            rest = rest.dropFirst(); out.empty = false
            if undo(&self) { did("Undone") } else { problems.append("Nothing to undo") }
        }

        for a in rest {
            out.empty = false
            switch a.does {
            case "open":
                if let s = a.stack, a.note == nil {
                    if let f = AppCommands.resolve(Router.replace("\\s+stack$", in: s, with: ""), in: stacks) { path = [.stack(f)]; out.moved = true; did("Opened \(f)") }
                    else { problems.append("Nothing called “\(s)”") }
                    break
                }
                guard let name = a.note, let n = named(name) else { missing(a); break }
                if open?.id != n.id { path = [.note(n.id)]; out.moved = true }
                did("Opened \(n.title)")
            case "go":
                out.moved = true
                switch a.to {
                case "back": path = Array(path.dropLast()); did("Back")
                case "recent": path = [.recent]; did("Recent notes")
                case "stacks": path = [.stacks]; did("Stacks")
                default: path = []; did("Home")
                }
            case "find":
                guard let q = a.query else { break }
                query = q; out.moved = true
                if path.last != .search { path.append(.search) }
                did("Looking for “\(q)”")
            case "new_stack":
                guard let name = a.name ?? a.title ?? a.stack else { problems.append("What should it be called?"); break }
                let f = makeStack(name)
                path = [.stack(f)]; out.moved = true; did("Made the stack \(f)")
            case "new_note":
                let kind = a.kind == "table" || (a.kind == nil && a.columns != nil) ? "table" : a.kind == "poem" ? "poem"
                    : a.kind == "text" || (a.kind == nil && a.items == nil && (a.text != nil || !Router.test("\\blist\\b", said))) ? "text" : "list"
                let place = a.stack.map { stack(for: $0) } ?? currentStack ?? home
                let title = a.title.map { Format.cap($0) } ?? (kind == "poem" ? "New poem" : kind == "list" ? "New list" : "New note")
                let n = Page(title: title, stack: place, kind: kind == "table" ? "text" : kind, list: ListState(title: title, grouped: kind == "list" && sorted), mine: a.title != nil)
                pages.insert(n, at: 0)
                if kind == "table" { if a.columns != nil || a.rows?.isEmpty == false { write(n.id, Format.Change(Format.newTable(a.columns ?? [], a.rows ?? []), "")) } }
                else if kind == "list" { let things = (a.items ?? a.text.map { [$0] } ?? []).map(Router.parseItem); if !things.isEmpty { _ = work(n.id, [.add(things)]) } }
                else if let t = a.text ?? a.items?.joined(separator: ", ") { _ = jot(n.id, Brain.ownWords(said, t)) }
                out.touched = Touch(id: n.id, items: (a.items?.suffix(1)).map { $0.map { Format.cap(Router.parseItem($0).name) } } ?? [])
                if !quiet { path = path.filter { if case .note = $0 { return false }; return true } + [.note(n.id)]; out.moved = true }
                did("New \(kind == "text" ? "note" : kind)" + (place.isEmpty ? "" : " in \(place)"), n.id); out.made = true
            case "add":
                guard let items = a.items else { break }
                guard let n = named(a.note) ?? a.note.map({ start($0, "list", in: &self) }) else { missing(a); break }
                if n.written { let t = items.joined(separator: ", "); did(jot(n.id, t), n.id); out.touched = Touch(id: n.id, text: t); break }
                let things = items.map(Router.parseItem), r = work(n.id, [.add(things)])
                if r.ok { out.touched = Touch(id: n.id, items: things.map { Format.cap($0.name) }); did(r.note, n.id) } else { problems.append(r.note) }
            case "write":
                guard let t = a.text ?? a.items?.joined(separator: ", ") else { break }
                let here = open.flatMap { $0.written ? $0 : nil }
                guard let n = named(a.note) ?? here ?? a.note.map({ start($0, "text", in: &self) }) else { missing(a); break }
                let words = rest.count == 1 ? Brain.ownWords(said, t) : t
                did(n.written ? jot(n.id, words) : work(n.id, [.add([NewItem(name: t)])]).note, n.id)
                out.touched = Touch(id: n.id, text: words)
            case "row":
                guard let cells = a.cells ?? a.items else { break }
                guard let n = named(a.note) else { missing(a); break }
                guard n.written, let body = Format.addRow(n.body, cells.enumerated().map { $0 == 0 ? $1 : Format.cap($1) }) else { problems.append("\(n.title) has no table"); break }
                write(n.id, Format.Change(body, "")); out.touched = Touch(id: n.id, row: true); did("Added \(cells.first { !$0.isEmpty } ?? "a row")", n.id)
            case "delete_row":
                guard let n = named(a.note) else { missing(a); break }
                guard n.written, let r = Format.dropRow(n.body, a.which) else { problems.append("There is no such row"); break }
                write(n.id, Format.Change(r.body, "")); did("Removed \(r.row)", n.id)
            case "tick", "untick", "remove":
                guard let items = a.items else { break }
                guard let n = named(a.note) else { missing(a); break }
                if n.written {
                    var any = ""
                    for i in items where a.does != "remove" { if let c = Format.command(pages[at(n.id)!].body, "\(a.does) \(i)") { write(n.id, c); any = c.note } }
                    if any.isEmpty { problems.append("“\(items[0])” is not a line in \(n.title)") } else { did(any, n.id) }
                    break
                }
                let r = work(n.id, [a.does == "tick" ? .check(items) : a.does == "untick" ? .uncheck(items) : .remove(items)])
                if r.ok { out.touched = Touch(id: n.id, items: items); did(r.note, n.id) } else { problems.append(r.note) }
            case "rename_item":
                guard let from = a.from else { break }
                guard let n = named(a.note) else { missing(a); break }
                let to = a.to.map { Router.parseItem($0) }, name = to?.name ?? from, qty = a.qty ?? to?.qty
                let r = work(n.id, [.rename(from: from, to: name, qty: qty)])
                if r.ok { out.touched = Touch(id: n.id, items: [Format.cap(name)]); did(name.lowercased() == from.lowercased() ? "\(Format.cap(from)): \(qty ?? "")" : r.note, n.id) } else { problems.append(r.note) }
            case "move_item":
                guard let item = a.item else { break }
                guard let n = named(a.note) else { missing(a); break }
                let r = work(n.id, [.move(item: item, to: a.to == "bottom" ? .bottom : .top)])
                if r.ok { did(r.note, n.id) } else { problems.append(r.note) }
            case "sort":
                guard let n = named(a.note) else { missing(a); break }
                if n.written { problems.append("Only a list can be sorted"); break }
                did(work(n.id, [.regroup(by: a.on == false ? .flat : .section)]).note, n.id)
            case "clear":
                guard let n = named(a.note, sure: true) else { missing(a); break }
                if n.written { write(n.id, Format.Change("", "")); did("Cleared the note", n.id) } else { did(work(n.id, [.clear]).note, n.id) }
            case "delete_last":
                guard let n = named(a.note) else { missing(a); break }
                if n.written { write(n.id, Format.Change(Format.withoutLast(n.body, poem: n.kind == "poem"), "")); did("Removed the last line", n.id) }
                else if let last = n.list.items.last { did(work(n.id, [.remove([last.name])]).note, n.id) }
            case "rename_note":
                guard let t = a.title else { break }
                guard let n = named(a.note), let i = at(n.id) else { missing(a); break }
                pages[i].title = Format.cap(t); pages[i].list.title = Format.cap(t); pages[i].mine = true
                out.touched = Touch(id: n.id); did("Renamed to \(Format.cap(t))")
            case "move_note":
                guard let s = a.stack else { break }
                guard let n = named(a.note), let i = at(n.id) else { missing(a); break }
                let f = stack(for: s)
                pages[i].stack = f; out.touched = Touch(id: n.id); did("Moved to \(f)")
            case "pin":
                guard let n = named(a.note), let i = at(n.id) else { missing(a); break }
                let want = a.on != false
                // Home holds three pins.
                if want, !n.pinned, pages.filter(\.pinned).count >= 3 { problems.append("Three notes are pinned already"); break }
                pages[i].pinned = want; did(want ? "Pinned" : "Unpinned")
            case "delete_note":
                guard let n = named(a.note, sure: true) else { missing(a); break }
                pages.removeAll { $0.id == n.id }; path.removeAll { $0 == .note(n.id) }
                if out.target == n.id { out.target = nil }
                did("Deleted \(n.title)")
            case "rename_stack":
                guard let s = a.stack, let f = AppCommands.resolve(s, in: stacks) else { problems.append("Nothing called “\(a.stack ?? "")”"); break }
                guard let t = a.title.map({ Format.cap($0) }), !stacks.contains(where: { $0.lowercased() == t.lowercased() }) else { problems.append("There is a stack with that name"); break }
                stacks = stacks.map { $0 == f ? t : $0 }; stackChanges.append(.renamed(f, t))
                for i in pages.indices where pages[i].stack == f { pages[i].stack = t }
                path = path.map { $0 == .stack(f) ? .stack(t) : $0 }
                did("Renamed to \(t)")
            case "delete_stack":
                guard let s = a.stack, let f = stacks.first(where: { Fuzzy.tokens($0) == Fuzzy.tokens(s) }) else { problems.append("Nothing called “\(a.stack ?? "")”"); break }
                let gone = Set(pages.filter { $0.stack == f }.map(\.id))
                pages.removeAll { gone.contains($0.id) }; stacks.removeAll { $0 == f }; stackChanges.append(.gone(f))
                path.removeAll { if case .note(let id) = $0 { return gone.contains(id) }; return $0 == .stack(f) }
                did("Deleted \(f) and its notes")
            case "ask": out.ask = a.question ?? "Which one do you mean?"
            case "nothing": out.empty = acts.count == 1
            default: break
            }
        }
        if !out.ok { out.note = problems.joined(separator: ". ") } else if !problems.isEmpty { out.note += ". " + problems.joined(separator: ". ") }
        return out
    }

    /// What becomes of an answer. Words said into a written note never disappear: when there is nothing to do with them, they are written down.
    /// Nil means the app's own rules should take it.
    public mutating func settle(_ given: [Act], said: String, quiet: Bool = false, undo: (inout Book) -> Bool = { _ in false }) -> Outcome? {
        guard !given.isEmpty else { return nil }
        let here = open, n = said.split(whereSeparator: { $0.isWhitespace }).count, only = given.count == 1 ? given[0].does : ""
        let words = Act("write") { $0.text = said }
        var acts = given
        if here?.written == true, only == "nothing" || (only == "ask" && n > 5) { acts = [words] }
        // A thought that is not for the app is still a thought.
        else if here == nil, only == "nothing", n >= 8 { return nil }
        let was = (pages, stacks)
        var out = carryOut(acts, said: said, quiet: quiet, undo: undo)
        if !out.ok, out.ask == nil, here?.written == true, !out.empty { out = carryOut([words], said: said, quiet: quiet) }
        // Saying what is already so changes nothing, and leaves nothing to take back.
        out.changed = out.ok && (pages != was.0 || stacks != was.1) && !acts.allSatisfy { $0.does == "undo" }
        if out.ok, !out.changed, acts.count == 1 { out.note = ["add": "Already on the list", "tick": "Already ticked", "untick": "It was not ticked"][acts[0].does] ?? out.note }
        if out.empty, out.note.isEmpty, out.ask == nil { out.note = "Nothing to change" }
        out.plain = acts.count == 1 && acts[0].does == "new_note"
        return out
    }
}
