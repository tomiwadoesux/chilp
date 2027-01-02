import Foundation
import ChilpCore

// Titles that write themselves, how a note looks, saying something for a note that is not on screen, and shelves.

extension AppModel {
    // MARK: titles

    /// The person's own title. It is never changed again by the app.
    func setTitle(_ id: String, _ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].title = t; notes[i].list.title = t; notes[i].named = "me"
        save()
    }

    /// Names a note once it has been left alone for a moment.
    func nameSoon(_ id: String, _ seconds: Double = 1.5) {
        waits[id]?.cancel()
        waits[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            self.waits[id] = nil
            // Not cancelled half way: once the asking has begun it is seen through.
            Task { await self.autoTitle(id) }
        }
    }

    /// Gives a note a short title from what is in it, unless the person has given it one.
    func autoTitle(_ id: String) async {
        guard let n = notes.first(where: { $0.id == id }), n.named != "me", !naming.contains(id) else { return }
        // A note from before titles were made: only one that still has no name of its own.
        if n.named == nil, !["New list", "New note", "New poem"].contains(n.title) { return }
        let lines = n.lines
        let size = lines.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).count
        // Named once, it is looked at again only when much more has been said.
        guard size > 0, n.named == nil || size >= (n.sized ?? 0) * 2 + ((n.sized ?? 0) < 6 ? 2 : 12) else { return }
        naming.insert(id)
        let items = n.isWritten ? [] : n.list.items.map(\.name)
        let text = items.isEmpty ? Format.plain(n.body) : items.joined(separator: ", ")
        var title = Titles.clean(await intent.title(text))
        if title.isEmpty || title.range(of: "^(?:new |voice )?(?:note|list|poem)$", options: [.regularExpression, .caseInsensitive]) != nil {
            title = Titles.quick(items: items, lines: lines)
        }
        naming.remove(id)
        // They may have named it themselves in the meantime.
        guard !title.isEmpty, let i = notes.firstIndex(where: { $0.id == id }), notes[i].named != "me", notes[i].title == n.title else { return }
        notes[i].title = title; notes[i].list.title = title
        notes[i].named = "auto"; notes[i].sized = size
        save()
    }

    // MARK: how a note looks

    /// A change to a written note, which can be undone. When a table came from simple rules, a model may set it out better a moment later.
    func apply(_ c: Format.Change, to id: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        if c.body != notes[i].body {
            bodyHistory[id] = Array(((bodyHistory[id] ?? []) + [notes[i].body]).suffix(50))
            notes[i].body = c.body
            notes[i].updatedAt = .now
            save()
        }
        change = c.note
        better(c, id)
    }

    /// A table that came from simple rules, set out by a model a moment later.
    func better(_ c: Format.Change, _ id: String) {
        guard let ask = c.ask else { return }
        Task {
            guard let t = await intent.table(columns: ask.columns, lines: ask.lines) else { return }
            // Only if nothing has been said since.
            guard let j = notes.firstIndex(where: { $0.id == id }), notes[j].body == c.body,
                  let body = Format.refine(c.body, columns: t.columns, rows: t.rows, replace: ask.rows), body != c.body else { return }
            notes[j].body = body
            save()
        }
    }

    /// "New heading, food", "make Friday bold": what it did to the open note, or nil when it was not about looks.
    func shape(_ said: String) -> String? {
        guard let id = currentNoteId, let n = notes.first(where: { $0.id == id }), n.kind != "poem" else { return nil }
        if n.kind == "list" { return formatList(id, said) }
        return Format.command(n.body, said, titles: notes.filter { $0.id != id }.map(\.title)) == nil ? nil : say(id, said)
    }

    /// A list that is given a heading, a table or bold words becomes a written note. Nil when it was only list talk.
    func formatList(_ id: String, _ said: String) -> String? {
        guard let i = notes.firstIndex(where: { $0.id == id }), !notes[i].isWritten,
              Format.aboutLooks(said) || Router.route(said, pointers: Pointers(notes[i].list.items)) == nil else { return nil }
        let was = notes[i].list
        let body = was.items.map { it -> String in "[\(it.checked ? "x" : " ")] \(it.name)" + (it.qty.map { " (\($0))" } ?? "") }.joined(separator: "\n")
        guard let c = Format.command(body, said, titles: notes.filter { $0.id != id }.map(\.title)), c.body != body else { return nil }
        wasList[id] = (list: was, body: c.body)
        notes[i].kind = "text"; notes[i].body = body
        apply(c, to: id)
        return c.note
    }

    /// A tap on a tick or a heading inside a written note.
    func touchBody(_ id: String, _ at: Int) {
        guard let n = notes.first(where: { $0.id == id }), let c = Format.touch(n.body, at) else { return }
        apply(c, to: id)
        ticked += 1
    }

    // MARK: a note that is not on screen

    /// The note meant by "in my TTG notes, add…", newest first.
    func meant(_ name: String, except: String? = nil) -> Note? {
        let newest = notes.filter { $0.id != except }.sorted { $0.updatedAt > $1.updatedAt }
        guard let t = Format.title(name, in: newest.map(\.title)) else { return nil }
        return newest.first { $0.title == t }
    }

    /// Something said for a note that is not on screen. The note it went to, or nil.
    func addTo(_ said: String, except: String? = nil) -> String? {
        for c in Format.addTo(said) {
            guard let n = meant(c.name, except: except), let i = notes.firstIndex(where: { $0.id == n.id }) else { continue }
            if n.isWritten { say(n.id, c.text); return n.id }
            var bare = c.text
            while let l = bare.last, ".!?".contains(l) { bare.removeLast() }
            let ops = Router.route("add " + c.text, pointers: Pointers(n.list.items)) ?? [.add([NewItem(name: bare)])]
            let r = Ops.apply(ops, to: n.list, history: history[n.id] ?? [])
            history[n.id] = r.history
            notes[i].list = r.state
            notes[i].updatedAt = .now
            change = r.applied.compactMap { Self.told($0) }.last ?? ""
            save()
            return n.id
        }
        return nil
    }

    // MARK: shelves

    func saveShelves() { UserDefaults.standard.set(try? JSONEncoder().encode(shelves), forKey: "shelves") }

    /// Makes a shelf, or finds the one already called that. Its name.
    @discardableResult
    func addShelf(_ name: String) -> String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let f = t.first else { return "" }
        let n = f.uppercased() + t.dropFirst()
        if let old = shelves.first(where: { $0.name.lowercased() == n.lowercased() }) { return old.name }
        shelves.insert(Shelf(name: n), at: 0)
        saveShelves()
        return n
    }

    func deleteShelf(_ name: String) { shelves.removeAll { $0.name == name }; saveShelves() }

    /// Puts stacks on a shelf. A stack stands on one shelf at a time.
    func shelve(_ stacks: [String], on shelf: String) {
        for i in shelves.indices {
            if shelves[i].name == shelf { shelves[i].stacks += stacks.filter { !shelves[i].stacks.contains($0) } }
            else { shelves[i].stacks.removeAll { stacks.contains($0) } }
        }
        selectedFolders = []; editing = false
        saveShelves()
    }

    func unshelve(_ stack: String) {
        for i in shelves.indices { shelves[i].stacks.removeAll { $0 == stack } }
        saveShelves()
    }

    /// What a shelf shows: the names of its stacks, the newest first, and the newest note of all.
    func front(of shelf: Shelf) -> (stacks: [String], note: Note?) {
        var newest: [String: Note] = [:]
        for n in notes where shelf.stacks.contains(n.folder) { if let o = newest[n.folder], o.updatedAt >= n.updatedAt { continue }; newest[n.folder] = n }
        let order = shelf.stacks.sorted { (newest[$0]?.updatedAt ?? .distantPast) > (newest[$1]?.updatedAt ?? .distantPast) }
        return (order, order.first.flatMap { newest[$0] })
    }

    /// Three things that would work on the screen in view, for the reply pill after a while of quiet. Always real names.
    func hints() -> [String] {
        let newest = notes.sorted { $0.updatedAt > $1.updatedAt }
        switch path.last {
        case .note(let id)?:
            guard let n = notes.first(where: { $0.id == id }) else { return [] }
            if n.isWritten { return ["new paragraph", "delete the last line", "call this " + (n.title.split(separator: " ").first.map(String.init) ?? "rent").lowercased()] }
            let open = n.list.items.first { !$0.checked }?.name.lowercased() ?? "the first one"
            return ["tick " + open, "add two more things", "put these in a table"]
        case .folder(let f)?: return ["new list", "open " + (notesIn(f).first?.title.lowercased() ?? "a note"), "move this to " + (folders.first { $0.name != f }?.name.lowercased() ?? "inbox")]
        case .search?: return ["what did I say about " + (newest.first?.title.split(separator: " ").last.map(String.init)?.lowercased() ?? "the deposit")]
        default:
            return ["add rice and beans", "what did I say about " + (newest.first?.title.split(separator: " ").last.map(String.init)?.lowercased() ?? "the deposit"), "open " + (folders.first?.name.lowercased() ?? "journal")]
        }
    }

    // MARK: for films only

    /// Notes in every format, as on boards 29, 29c and 29d.
    func seedFormats() {
        func make(_ title: String, _ body: String) {
            guard !notes.contains(where: { $0.title == title }) else { return }
            var n = Note(title: title, folder: "Journal", list: ListState(title: title), kind: "text", body: body)
            n.named = "me"
            notes.append(n)
        }
        make("Sunday service", """
        The farmer ==waits for the rain== and does not pull the seed up to look at it.

        # What stayed with me
        Waiting is **work** you cannot see, and *nobody claps for it.*
        > Sit still long enough to hear the thing you asked for.

        ## For this week
        Call Mum ~~Tuesday~~ Wednesday
        Bring the __blue folder__
        The rest is in [[Rain on the roof]]
        ` hall wifi: grace-2026
        """)
        make("Album night", """
        # Bring
        [x] Speaker and the long cable
        [ ] Two chairs from upstairs
        [ ] Ice, two bags

        # Running order
        1. Everyone picks one song
        1. Food at the slow part
        1. Play the whole album

        # Food
        * Chin chin
        * Drinks
          - Zobo, no sugar
          - Water

        #~ Old set list
        One
        Two
        Three
        """)
        make("TTG notes", """
        Things Kendrick does with his voice, and where the beat turns.

        | Song | Time | What I heard |
        | tv off | 2:10 | The beat flips into a new song |
        | reincarnated | 0:42 | Voice goes rough, like an old record |
        | peekaboo | 1:05 | Says it twice, second one quieter |
        """)
        save()
    }
}
