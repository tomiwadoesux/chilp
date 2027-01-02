import Foundation
import ChilpCore

// Everything that is said goes through here: what needs no thinking is done at once, the rest is asked of the cloud brain, and
// whatever it changes goes back in one step. The rules themselves are in ChilpCore (Brain.swift, Book.swift), where they are tested.

/// All that a spoken request can change.
struct Snapshot {
    var notes: [Note], extraFolders: [String], shelves: [Shelf], bands: [String: Int], made: [String: Double]
    var history: [String: [ListState]], bodyHistory: [String: [String]], path: [Route]
}
/// How it was before a spoken request, and just after.
struct Step { var before: Snapshot, after: Snapshot, at: Date }

extension AppModel {
    var snapshot: Snapshot { Snapshot(notes: notes, extraFolders: extraFolders, shelves: shelves, bands: bands, made: made, history: history, bodyHistory: bodyHistory, path: path) }

    /// True when the last spoken request is what Undo means here: it changed this note or was only just said, and nothing was changed by hand since.
    func stepIsLast(_ id: String?) -> Bool {
        guard let s = steps.last else { return false }
        let hit = id.map { i in s.before.notes.first { $0.id == i } != s.after.notes.first { $0.id == i } } ?? false
        if !hit, Date.now.timeIntervalSince(s.at) > 120 { return false }
        guard let id else { return true }
        return history[id] ?? [] == s.after.history[id] ?? [] && bodyHistory[id] ?? [] == s.after.bodyHistory[id] ?? []
    }

    /// Puts back what the last spoken request changed, and leaves everything else as it is now.
    func stepBack() {
        guard let s = steps.popLast() else { return }
        let was = Dictionary(s.before.notes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), became = Dictionary(s.after.notes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let made = Set(became.keys).subtracting(was.keys), hit = Set(was.keys.filter { became[$0] != was[$0] }).union(made)
        let gone = s.before.notes.filter { became[$0.id] == nil }
        notes = notes.filter { !made.contains($0.id) }.map { hit.contains($0.id) ? was[$0.id] ?? $0 : $0 }
        notes += gone.filter { g in !notes.contains { $0.id == g.id } }
        for id in hit { history[id] = s.before.history[id]; bodyHistory[id] = s.before.bodyHistory[id] }
        if s.before.extraFolders != s.after.extraFolders {
            extraFolders = s.before.extraFolders + extraFolders.filter { !s.after.extraFolders.contains($0) && !s.before.extraFolders.contains($0) }
            bands.merge(s.before.bands) { _, old in old }; self.made.merge(s.before.made) { _, old in old }
            saveStacks()
        }
        if s.before.shelves != s.after.shelves { shelves = s.before.shelves; saveShelves() }
        touched = nil
        func there(_ r: Route) -> Bool {
            switch r {
            case .note(let id): return notes.contains { $0.id == id }
            case .folder(let f): return folders.contains { $0.name == f }
            default: return true
            }
        }
        // A page that went away with it comes back too.
        if s.before.path.contains(where: { !s.after.path.contains($0) && !s.after.holds($0) }) { path = s.before.path }
        else if !path.allSatisfy(there) { path = s.before.path.allSatisfy(there) ? s.before.path : [] }
        save()
    }

    // MARK: to the rules and back

    private func page(_ n: Note) -> Page { Page(id: n.id, title: n.title, stack: n.folder, kind: n.kind, body: n.body, list: n.list, pinned: n.pinned, mine: n.named == "me") }

    func book() -> Book {
        var b = Book(pages: notes.sorted { $0.updatedAt > $1.updatedAt }.map(page), stacks: folders.map(\.name), path: path.map {
            switch $0 {
            case .note(let id): return .note(id)
            case .folder(let f): return .stack(f)
            case .folders: return .stacks
            case .recent: return .recent
            case .search: return .search
            case .shelves: return .shelves
            case .shelf(let s): return .shelf(s)
            }
        })
        b.lists = history; b.bodies = bodyHistory
        b.home = Prefs.home; b.sorted = Prefs.sorted
        return b
    }

    /// Copies back what is different.
    private func adopt(_ b: Book, _ old: Book) {
        for c in b.stackChanges {
            switch c {
            case .made(let n): addFolder(n)
            case .renamed(let a, let n): renameFolder(a, to: n)
            case .gone(let n): selectedFolders = [n]; deleteFolders()
            }
        }
        let kept = Set(b.pages.map(\.id))
        notes.removeAll { !kept.contains($0.id) }
        for p in b.pages {
            guard let i = notes.firstIndex(where: { $0.id == p.id }) else {
                var n = Note(title: p.title, folder: p.stack, list: p.list, kind: p.kind, body: p.body)
                n.id = p.id; n.pinned = p.pinned; n.named = p.mine ? "me" : nil
                notes.append(n)
                continue
            }
            let was = page(notes[i])
            if was == p { continue }
            if p.title != was.title { notes[i].title = p.title; notes[i].named = "me" }
            notes[i].folder = p.stack; notes[i].kind = p.kind; notes[i].body = p.body; notes[i].list = p.list; notes[i].pinned = p.pinned
            if p.body != was.body || p.list != was.list || p.stack != was.stack { notes[i].updatedAt = .now }
        }
        history = b.lists; bodyHistory = b.bodies
        if let q = b.query { searchQuery = q; questions += 1 }
        if b.path != old.path {
            for case .note(let id) in b.path { grewFrom[id] = nil }
            editing = false; selected = []
            path = b.path.map {
                switch $0 {
                case .note(let id): return .note(id)
                case .stack(let f): return .folder(f)
                case .stacks: return .folders
                case .recent: return .recent
                case .search: return .search
                case .shelves: return .shelves
                case .shelf(let s): return .shelf(s)
                }
            }
        }
        save()
        for (id, c) in b.asks { better(c, id) }
    }

    // MARK: asking

    /// How long "it" and "and eggs" still mean what was said before.
    private static let fresh: TimeInterval = 300

    /// What the brain is shown.
    func seen() -> Brain.Seen {
        let b = book()
        var w = Brain.Seen(screen: "home", open: b.open, stacks: b.stacks, notes: b.pages)
        switch path.last {
        case .folder(let f)?: w.screen = "stack " + f
        case .folders?: w.screen = "stacks"
        case .recent?: w.screen = "recent"
        case .shelves?: w.screen = "shelves"
        case .shelf(let s)?: w.screen = "shelf " + s
        case .search?:
            w.screen = "search"
            let asked = Find.words(searchQuery)
            var hits: [(note: Note, points: Int)] = []
            for n in notes {
                let p = Find.score(title: n.title, lines: n.lines, asked: asked)
                if p > 0 { hits.append((n, p)) }
            }
            hits.sort { a, b in a.points == b.points ? a.note.updatedAt > b.note.updatedAt : a.points > b.points }
            w.found = hits.map(\.note.title)
        default: break
        }
        if let t = touched, Date.now.timeIntervalSince(t.at) < Self.fresh, let n = notes.first(where: { $0.id == t.what.id }) {
            w.touched = Brain.Touched(title: n.title, items: t.what.items, row: t.what.row, text: t.what.text)
        }
        if let s = saidLast, Date.now.timeIntervalSince(s.at) < Self.fresh { w.said = s.text }
        return w
    }

    /// Carries out what was answered, as one step that can be taken back.
    private func settle(on acts: [Act], _ said: String, quiet: Bool) -> Book.Outcome? {
        var b = book(), old = b, before = snapshot
        let out = b.settle(acts, said: said, quiet: quiet) { b in
            // The app's own Undo, which can reach further back than this request.
            let id = self.currentNoteId ?? "", had = self.canTakeBack(id)
            guard had else { return false }
            self.undoLast(id)
            b = self.book(); old = b; before = self.snapshot
            return true
        }
        guard let out else { return nil }
        adopt(b, old)
        if out.changed { steps.append(Step(before: before, after: snapshot, at: .now)); if steps.count > 20 { steps.removeFirst() } }
        saidLast = (said, .now)
        if let t = out.touched { touched = (t, .now) }
        // A note that was simply made is there to see. Everything else says what it did, with Undo beside it.
        change = out.changed && out.ask == nil && !out.plain ? out.note : ""
        if let id = out.target { nameSoon(id) }
        note(said, acts, out.ask ?? out.note)
        return out
    }

    private func canTakeBack(_ id: String) -> Bool {
        if stepIsLast(id.isEmpty ? nil : id) { return true }
        guard let n = notes.first(where: { $0.id == id }) else { return false }
        return !(n.isWritten ? bodyHistory[id] ?? [] : []).isEmpty || (!n.isWritten && !(history[id] ?? []).isEmpty) || wasList[id]?.body == n.body
    }

    /// What needs no thinking, done on the phone at once: going home or back, taking back, "in my TTG notes, add…", how the open note
    /// looks, counting, and shelves. Nil when it is none of these.
    func atOnce(_ said: String, quiet: Bool = false) -> Book.Outcome? {
        let here = currentNoteId.flatMap { id in notes.first { $0.id == id } }
        func done(_ note: String, _ set: (inout Book.Outcome) -> Void = { _ in }) -> Book.Outcome {
            saidLast = (said, .now)
            var o = Book.Outcome(); o.ok = true; o.empty = false; o.note = note; set(&o)
            return o
        }
        switch Brain.plainOrder(said) {
        case .home?: path = []; return done("Home") { $0.moved = true }
        case .back?: if !path.isEmpty { path.removeLast() }; return done("Back") { $0.moved = true }
        case .undo?:
            guard canTakeBack(here?.id ?? "") else { return done("Nothing to undo") { $0.ok = false } }
            undoLast(here?.id ?? "")
            return done("Undone")
        case nil: break
        }

        // A row for a table goes at once only when there is clearly something for every column, and "six eggs, actually make it a dozen" has to be understood first.
        let to = Format.addTo(said).lazy.compactMap { c in self.meant(c.name, except: quiet ? nil : here?.id).map { (c.text, $0) } }.first
        let loose = to.map { t, n in Brain.mended(t) || (Brain.kind(n.kind, n.body) == "table" && !Format.fills(n.body, t)) } ?? false
        if !loose {
            let before = snapshot
            if let there = addTo(said, except: quiet ? nil : here?.id) {
                steps.append(Step(before: before, after: snapshot, at: .now))
                touched = (Book.Touch(id: there, text: said), .now)
                let what = quiet ? change : "Added to \(notes.first { $0.id == there }?.title ?? "it")"
                if !quiet { change = what }
                return done(what) { $0.target = there; $0.changed = true }
            }
        }
        if !quiet, let here, let looks = shape(said) {
            nameSoon(here.id)
            return done(looks) { $0.target = here.id; $0.changed = !change.isEmpty }
        }
        // "Remove the last two" is counted here, and "call this rent" is a name. Neither is left to a guess.
        if let here, !here.isWritten, let some = Brain.counted(said, here.list.items.map(\.name)) { return settle(on: [some], said, quiet: false) }
        if here != nil, let name = Brain.givenName(said) { return settle(on: [Act("rename_note") { $0.title = name }], said, quiet: false) }
        if let cmd = AppCommands.parse(said) {
            var ours = false
            switch cmd {
            case .shelves, .newShelf, .shelve: ours = true
            case .open(let name): ours = name.hasSuffix(" shelf") || name.hasSuffix(" case")
            default: break
            }
            if ours {
                let before = snapshot, r = perform(cmd)
                if shelves != before.shelves { steps.append(Step(before: before, after: snapshot, at: .now)) }
                change = ""
                return done(r.note) { $0.ok = r.ok; $0.moved = true }
            }
        }
        return nil
    }

    /// Asks the cloud brain about one phrase and does what it answers. Nil means the app's own rules should take it: the phrase is long
    /// talk, or the cloud did not answer.
    func think(_ said: String, quiet: Bool = false, still: () -> Bool = { true }) async -> Book.Outcome? {
        let here = currentNoteId.flatMap { id in notes.first { $0.id == id } }
        guard Brain.needed(said, open: here?.kind) else { return nil }
        guard var acts = await intent.brain(screen: Brain.describe(seen()), said: said) else { return nil }
        guard still() else { return Book.Outcome() }
        // Another page was opened while waiting: it is still about the note that was open when it was said.
        if let here, currentNoteId != here.id {
            guard let now = notes.first(where: { $0.id == here.id }) else { return nil }
            let free: Set<String> = ["open", "go", "find", "new_note", "new_stack", "rename_stack", "delete_stack", "undo", "ask", "nothing"]
            acts = acts.map { a in a.note != nil || free.contains(a.does) ? a : { var x = a; x.note = now.title; return x }() }
        }
        return settle(on: acts, said, quiet: quiet)
    }

    /// What was said into the New note button finds its place: a new note, another note, or an order to the app.
    func place() async {
        let said = spoken.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, whole = said.joined(separator: " ")
        // Headings and tables are set out phrase by phrase, long talk is a note as it is, and a note that was given its title is kept as said.
        guard !whole.isEmpty, spokenTitle == nil, !said.contains(where: { Format.command("", $0) != nil }) else { settle(); return }
        phase = .thinking
        var out = atOnce(whole, quiet: true)
        if out == nil { out = await think(whole, quiet: true) { compose == .hear } }
        phase = .idle
        guard compose == .hear else { return }
        guard let out else { settle(); return }
        spoken = []; lastTiming = nil
        if out.ok { tick += 1 } else { warn += 1 }
        if let id = out.target, !out.moved {
            let what = change
            transcript = ""; lastNote = ""
            // Only a note that is new goes away again when it is left empty.
            if out.made { freshId = id }
            handOver(.note(id))
            Task { try? await Task.sleep(for: .milliseconds(420)); change = what }
        } else {
            compose = .idle
            transcript = whole; lastNote = out.ask ?? out.note
        }
    }

    /// One request, kept in the log that the person can share: what was said, what was answered, and what came of it.
    private func note(_ said: String, _ acts: [Act], _ came: String) {
        let did = acts.map { a -> String in
            let what: String = a.items?.joined(separator: ", ") ?? a.text ?? a.title ?? a.query ?? ""
            return [a.does, a.note ?? a.stack ?? "", what].filter { !$0.isEmpty }.joined(separator: " ")
        }
        let line: [String: Any] = ["at": Date.now.ISO8601Format(), "said": said, "acts": did, "note": came]
        guard let data = try? JSONSerialization.data(withJSONObject: line) else { return }
        writeLog(data)
    }
}

private extension Snapshot {
    func holds(_ r: Route) -> Bool {
        switch r {
        case .note(let id): return notes.contains { $0.id == id }
        case .folder(let f): return extraFolders.contains(f) || notes.contains { $0.folder == f }
        default: return true
        }
    }
}
