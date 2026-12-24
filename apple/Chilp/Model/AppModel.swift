import Foundation
import Observation
import ChilpCore

struct Note: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.lowercased()
    var title: String
    var folder: String
    var list: ListState
    var updatedAt: Date = .now
    var pinned: Bool = false

    init(title: String, folder: String, list: ListState) {
        self.title = title; self.folder = folder; self.list = list
    }

    // Older saved notes have no "pinned" key, so every field is read leniently.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString.lowercased()
        title = try c.decode(String.self, forKey: .title)
        folder = try c.decode(String.self, forKey: .folder)
        list = try c.decode(ListState.self, forKey: .list)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
    }

    var done: Int { list.items.filter { $0.checked }.count }
    /// One line for cards and rows: the first few item names.
    var preview: String {
        list.items.isEmpty ? "Empty" : list.items.prefix(6).map { $0.name }.joined(separator: ", ")
    }
}

enum Phase: Equatable { case booting, idle, listening, transcribing, thinking, error(String) }

struct Turn: Codable {
    var at: Date
    var said: String
    var before: [String]
    var ops: [String]
    var rejected: [String]
    var after: [String]
    var timing: Timing
}

@MainActor
@Observable
final class AppModel {
    var notes: [Note] = []
    var openNoteId: String?
    var phase: Phase = .booting
    var transcript = ""
    var liveTranscript = ""
    var lastTiming: Timing?
    var lastNote = ""
    var tick = 0
    var warn = 0
    var turns = 0
    var modelStatus = "checking the on-device model"
    /// Where the app is. Voice commands move this as well as taps.
    var path: [Route] = []
    var searchQuery = ""

    private var history: [String: [ListState]] = [:]
    let speech = SpeechEngine()
    let intent = IntentEngine()

    var openNote: Note? { notes.first { $0.id == openNoteId } }
    /// Folders the person made that may still be empty.
    var extraFolders: [String] = UserDefaults.standard.stringArray(forKey: "folders") ?? []
    private func saveFolders() { UserDefaults.standard.set(extraFolders, forKey: "folders") }

    /// Every folder, newest first by its most recently changed note.
    var folders: [(name: String, count: Int)] {
        var count: [String: Int] = [:]
        var latest: [String: Date] = [:]
        for n in notes {
            count[n.folder, default: 0] += 1
            latest[n.folder] = max(latest[n.folder] ?? .distantPast, n.updatedAt)
        }
        for f in extraFolders where count[f] == nil { count[f] = 0; latest[f] = .distantPast }
        return count.keys
            .sorted { a, b in
                let da = latest[a] ?? Date.distantPast
                let db = latest[b] ?? Date.distantPast
                return da == db ? a < b : da > db
            }
            .map { ($0, count[$0] ?? 0) }
    }

    var pinned: [Note] { Array(notes.filter { $0.pinned }.sorted { $0.updatedAt > $1.updatedAt }.prefix(3)) }
    var recent: [Note] { notes.filter { !$0.pinned }.sorted { $0.updatedAt > $1.updatedAt } }
    func notesIn(_ folder: String) -> [Note] { notes.filter { $0.folder == folder }.sorted { $0.updatedAt > $1.updatedAt } }

    func addFolder(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !folders.contains(where: { $0.name.lowercased() == n.lowercased() }) else { return }
        extraFolders.append(n)
        saveFolders()
        // The band on a folder's stack sits in one of five places, picked at random once and kept.
        bands[n] = Int.random(in: 0..<Self.bandPositions.count)
        UserDefaults.standard.set(bands, forKey: "bands")
    }

    // MARK: folders as banded stacks

    static let bandPositions = [56, 76, 96, 116, 128]
    var bands: [String: Int] = (UserDefaults.standard.dictionary(forKey: "bands") as? [String: Int]) ?? [:]

    /// Where the band sits for this folder, in points from the top of the 160pt drawing.
    func bandOf(_ name: String) -> Int {
        if let b = bands[name] { return Self.bandPositions[abs(b) % Self.bandPositions.count] }
        var h: UInt32 = 0
        for u in name.unicodeScalars { h = h &* 31 &+ u.value }
        return Self.bandPositions[Int(h % UInt32(Self.bandPositions.count))]
    }

    /// The day a folder last changed, or nil when it is empty.
    func lastChanged(_ folder: String) -> Date? { notesIn(folder).first?.updatedAt }

    // MARK: edit mode

    var editing = false
    var selected: Set<String> = []
    var showNewFolder = false

    func toggleSelected(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func deleteSelected() {
        notes.removeAll { selected.contains($0.id) }
        for id in selected { history[id] = nil }
        selected = []
        editing = false
        save()
    }

    // MARK: sample notes and test launches

    /// Sample notes that match the design boards, for screenshots and first looks.
    func seedDemo() {
        func mk(_ title: String, _ folder: String, _ daysAgo: Double, _ items: [(String, Bool)], pinned: Bool = false) -> Note {
            var n = Note(title: title, folder: folder, list: ListState(title: title, items: items.map { Item(name: $0.0, checked: $0.1) }))
            n.updatedAt = Date.now.addingTimeInterval(-daysAgo * 86400)
            n.pinned = pinned
            return n
        }
        notes = [
            mk("Grocery list", "Lists", 0, [("Milk", false), ("Eggs", false), ("Bananas", true), ("Bread", true), ("Coffee", false), ("Greek yogurt", false), ("Plantain", false), ("Charger", false)], pinned: true),
            mk("Dinner for six", "Lists", 1, [("Jollof base", false), ("Two chickens", true), ("Plantain", false), ("Pepper mix", false), ("Soft drinks", false), ("Ice", false), ("Paper plates", false)]),
            mk("Packing list", "Lists", 5, [("Charger", false), ("Passport", false), ("Two shirts", false), ("Toothbrush", false), ("Notebook", false), ("Umbrella", false)]),
            mk("Things to return", "Lists", 8, [("The charger", false), ("The blue folder", false), ("The borrowed book", false)]),
            mk("Showroom follow-ups", "Hungkee", 1.2, [("Call the Ibadan dealer about the March order", true), ("Send the new price list", false), ("Book the truck for Thursday", false), ("Confirm spare parts", false), ("Update the client group", false)], pinned: true),
            mk("Price list questions", "Hungkee", 12, [("Ask about the new model", false), ("Delivery dates for January", false)]),
            mk("Morning pages", "Journal", 3, [("Woke early", false), ("Wrote before the house was up", false), ("Quiet until seven", false)]),
            mk("Rain on the roof", "Poems", 5.5, [("First two lines", false), ("And a rhyme still to fix", false)]),
            mk("Things to sort", "Inbox", 8.5, [("Charger", false), ("The blue folder", false), ("The borrowed book", false), ("And the spare key", false)]),
            mk("Jollof base", "Recipes", 12.5, [("Tomato", false), ("Pepper", false), ("Onion", false), ("Thyme", false), ("Stock", false)]),
            mk("Doorbell", "Ideas", 24, [("A quieter doorbell for the afternoon nap", false)]),
            mk("Schedule", "Work", 33, [("Draft the delivery schedule for the first week", false), ("Order the display stands", false)]),
        ]
        let order = ["Lists": 2, "Hungkee": 0, "Journal": 3, "Poems": 1, "Inbox": 4, "Recipes": 2, "Ideas": 0, "Work": 3]
        bands = order
        UserDefaults.standard.set(bands, forKey: "bands")
        history = [:]
        save()
    }

    /// Test launches: "-screen allFolders" (or folder, folderList, recent, recentList, newFolder, edit, home)
    /// loads the sample notes and opens that screen, so each one can be photographed.
    func applyLaunchScreen() {
        guard let screen = UserDefaults.standard.string(forKey: "screen") else { return }
        if !notes.contains(where: { $0.title == "Showroom follow-ups" }) { seedDemo() }
        let d = UserDefaults.standard
        switch screen {
        case "allFolders": path = [.folders]
        case "folder": d.set(true, forKey: "folderAsGrid"); path = [.folder("Lists")]
        case "folderList": d.set(false, forKey: "folderAsGrid"); path = [.folder("Lists")]
        case "recent": d.set(true, forKey: "recentAsGrid"); path = [.recent]
        case "recentList": d.set(false, forKey: "recentAsGrid"); path = [.recent]
        case "newFolder": path = []; showNewFolder = true
        case "edit": path = []; editing = true
        default: path = []
        }
    }

    @discardableResult
    func addNote(in folder: String, title: String = "New list") -> Note {
        let note = Note(title: title, folder: folder, list: ListState(title: title))
        notes.append(note)
        save()
        return note
    }

    func togglePin(_ id: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        if !notes[i].pinned && notes.filter({ $0.pinned }).count >= 3 { warn += 1; return }
        notes[i].pinned.toggle()
        save()
    }

    func delete(_ id: String) {
        notes.removeAll { $0.id == id }
        history[id] = nil
        save()
    }

    func deleteAll() {
        notes = []
        history = [:]
        save()
    }

    func setGrouped(_ id: String, _ on: Bool) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].list.grouped = on
        save()
    }

    /// A tap on a row ticks or unticks it, and can be undone like a spoken change.
    func toggleItem(_ noteId: String, _ itemId: String) {
        guard let i = notes.firstIndex(where: { $0.id == noteId }), let j = notes[i].list.items.firstIndex(where: { $0.id == itemId }) else { return }
        var h = history[noteId] ?? []
        h.append(notes[i].list)
        if h.count > 50 { h.removeFirst(h.count - 50) }
        history[noteId] = h
        notes[i].list.items[j].checked.toggle()
        notes[i].updatedAt = .now
        save()
        tick += 1
    }

    func undoLast(_ id: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), var h = history[id], let prev = h.popLast() else { warn += 1; return }
        notes[i].list = prev
        history[id] = h
        save()
        tick += 1
    }

    // MARK: boot and persistence

    private var file: URL { URL.documentsDirectory.appending(path: "notes.json") }
    private var logFile: URL { URL.documentsDirectory.appending(path: "sessions.jsonl") }

    func boot() async {
        load()
        if notes.isEmpty {
            notes = [Note(title: "Grocery list", folder: "Lists", list: ListState(title: "Grocery list"))]
            if extraFolders.isEmpty { extraFolders = ["Inbox"]; saveFolders() }
            save()
        }
        applyLaunchScreen()
        // The language model is checked even when speech setup fails, so one
        // problem never hides the other.
        modelStatus = await intent.prepare()
        do {
            try await speech.prepare()
            phase = .idle
        } catch {
            phase = .error("Speech: \(error.localizedDescription)")
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: file), let n = try? JSONDecoder().decode([Note].self, from: data) else { return }
        notes = n
    }

    func save() {
        if let data = try? JSONEncoder().encode(notes) { try? data.write(to: file, options: .atomic) }
    }

    func open(_ note: Note) { openNoteId = note.id }

    // MARK: the loop

    func pressDown() {
        guard phase == .idle else { return }
        transcript = ""; liveTranscript = ""; lastNote = ""
        Task {
            do {
                try await speech.start { [weak self] live in self?.liveTranscript = live }
                phase = .listening
                tick += 1
            } catch {
                phase = .error("Mic: \(error.localizedDescription)")
                try? await Task.sleep(for: .seconds(2))
                phase = .idle
            }
        }
    }

    /// The note on screen, if the top of the stack is a note.
    var currentNoteId: String? {
        if case .note(let id)? = path.last { return id }
        return nil
    }

    /// The folder in view: the open folder page, or the open note's folder.
    var currentFolder: String? {
        if case .folder(let name)? = path.last { return name }
        if let id = currentNoteId { return notes.first { $0.id == id }?.folder }
        return nil
    }

    /// Carry out a spoken app command. Returns a short line saying what happened.
    func perform(_ cmd: AppCommand) -> (ok: Bool, note: String) {
        switch cmd {
        case .home:
            path = []
            return (true, "Home")
        case .back:
            if !path.isEmpty { path.removeLast() }
            return (true, "Back")
        case .recent:
            path = [.recent]
            return (true, "Recent")
        case .open(let spoken):
            if let f = AppCommands.resolve(spoken, in: folders.map { $0.name }) {
                path = [.folder(f)]
                return (true, "Opened \(f)")
            }
            let byNewest = notes.sorted { $0.updatedAt > $1.updatedAt }
            if let t = AppCommands.resolve(spoken, in: byNewest.map { $0.title }), let n = byNewest.first(where: { $0.title == t }) {
                path = [.note(n.id)]
                return (true, "Opened \(n.title)")
            }
            return (false, "Nothing called “\(spoken)”")
        case .newFolder(let name):
            addFolder(name)
            path = [.folder(AppCommands.resolve(name, in: folders.map { $0.name }) ?? name)]
            return (true, "Made the folder \(name)")
        case .newList(let title, let folder):
            var target = currentFolder ?? "Inbox"
            if let folder {
                if let f = AppCommands.resolve(folder, in: folders.map { $0.name }) { target = f }
                else { addFolder(folder); target = folder }
            }
            let n = addNote(in: target, title: title ?? "New list")
            path.append(.note(n.id))
            return (true, "New list in \(target)")
        case .pin, .unpin:
            guard let id = currentNoteId, let i = notes.firstIndex(where: { $0.id == id }) else { return (false, "Open a note first") }
            let want = cmd == .pin
            if notes[i].pinned == want { return (true, want ? "Already pinned" : "Not pinned") }
            if want && notes.filter({ $0.pinned }).count >= 3 { return (false, "Three notes are pinned already") }
            notes[i].pinned = want
            save()
            return (true, want ? "Pinned" : "Unpinned")
        case .move(let folder):
            guard let id = currentNoteId, let i = notes.firstIndex(where: { $0.id == id }) else { return (false, "Open a note first") }
            let target = AppCommands.resolve(folder, in: folders.map { $0.name }) ?? folder
            addFolder(target)
            notes[i].folder = target
            notes[i].updatedAt = .now
            save()
            return (true, "Moved to \(target)")
        case .renameNote(let title):
            guard let id = currentNoteId, let i = notes.firstIndex(where: { $0.id == id }) else { return (false, "Open a note first") }
            notes[i].title = title
            notes[i].list.title = title
            save()
            return (true, "Renamed to \(title)")
        case .search(let q):
            searchQuery = q
            if path.last != .search { path.append(.search) }
            return (true, "Searching for “\(q)”")
        }
    }

    func pressUp() {
        guard phase == .listening else { return }
        phase = .transcribing
        Task {
            let t0 = Date()
            let said = await speech.stop()
            let sttMs = Int(Date().timeIntervalSince(t0) * 1000)
            transcript = said
            guard !said.isEmpty else { phase = .idle; return }

            // App commands first: "open lists", "pin this", "move this to work".
            if let cmd = AppCommands.parse(said) {
                let outcome = perform(cmd)
                lastNote = outcome.note
                lastTiming = nil
                if outcome.ok { tick += 1 } else { warn += 1 }
                phase = .idle
                return
            }

            // Anything else is written into a note: the one on screen, or a fresh one.
            let noteId: String
            if let id = currentNoteId { noteId = id }
            else {
                let fresh = addNote(in: currentFolder ?? "Inbox")
                noteId = fresh.id
                path.append(.note(fresh.id))
            }
            guard let idx = notes.firstIndex(where: { $0.id == noteId }) else { phase = .idle; return }
            let note = notes[idx]
            phase = .thinking
            let before = note.list
            let hist = history[note.id] ?? []
            let result = await Pipeline.handle(said, state: before, history: hist, intent: intent, sttMs: sttMs)
            notes[idx].list = result.result.state
            notes[idx].updatedAt = .now
            history[note.id] = result.result.history
            lastTiming = result.timing
            lastNote = result.note
            turns += 1
            save()
            log(before: before, result: result, said: said)
            if result.result.applied.contains(where: { $0.kind != "noop" }) { tick += 1 } else { warn += 1 }
            phase = .idle
        }
    }

    func log(before: ListState, result: Pipeline.Outcome, said: String) {
        let turn = Turn(
            at: .now, said: said,
            before: before.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name },
            ops: result.ops.map { "\($0)" },
            rejected: result.result.rejected.map { $0.reason },
            after: result.result.state.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name },
            timing: result.timing)
        guard var data = try? JSONEncoder().encode(turn) else { return }
        data.append(0x0A)
        if let h = try? FileHandle(forWritingTo: logFile) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: logFile) }
    }

    func logText() -> String { (try? String(contentsOf: logFile, encoding: .utf8)) ?? "" }

    func clearOpen() {
        guard let note = openNote, let idx = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[idx].list.items = []
        history[note.id] = []
        save()
    }
}
