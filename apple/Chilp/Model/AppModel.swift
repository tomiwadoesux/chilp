import AVFoundation
import SwiftUI
import UIKit
import Observation
import ChilpCore

struct Note: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.lowercased()
    var title: String
    var folder: String
    var list: ListState
    var updatedAt: Date = .now
    var pinned: Bool = false
    /// "list", "text" or "poem". Text keeps paragraphs and a poem keeps its lines, both in `body`.
    var kind: String = "list"
    var body: String = ""
    /// Who gave it its title: "me" or "auto". One the person chose is never changed. `sized`: how many words it had when it was named.
    var named: String?
    var sized: Int?

    init(title: String, folder: String, list: ListState, kind: String = "list", body: String = "") {
        self.title = title; self.folder = folder; self.list = list; self.kind = kind; self.body = body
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
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "list"
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        named = try c.decodeIfPresent(String.self, forKey: .named)
        sized = try c.decodeIfPresent(Int.self, forKey: .sized)
    }

    var done: Int { list.items.filter { $0.checked }.count }
    /// One line for cards and rows: the first few item names.
    var preview: String {
        if kind == "poem" { let l = poemLines.filter { !$0.isEmpty }; return l.isEmpty ? "Empty" : l.prefix(2).joined(separator: " / ") }
        if kind == "text" { let p = paragraphs.joined(separator: " "); return p.isEmpty ? "Empty" : p }
        return list.items.isEmpty ? "Empty" : list.items.prefix(6).map { $0.name }.joined(separator: ", ")
    }

    var isWritten: Bool { kind == "text" || kind == "poem" }
    /// A text note's paragraphs.
    var paragraphs: [String] {
        Format.plain(body).components(separatedBy: "\n").map { l -> String in
            let t = l.trimmingCharacters(in: .whitespaces)
            // On a small page a tick is drawn as a tick.
            return t.hasPrefix("[x] ") ? "✓ " + t.dropFirst(4) : t.hasPrefix("[ ] ") ? "○ " + t.dropFirst(4) : t
        }.filter { !$0.isEmpty }
    }
    /// A poem's lines; an empty string marks the gap between verses.
    var poemLines: [String] {
        var out: [String] = []
        for l in body.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if l.isEmpty && (out.last?.isEmpty ?? true) { continue }
            out.append(l)
        }
        return out
    }
    /// The lines to show for any kind of note: on a stack's front page, in previews, in search.
    var lines: [String] {
        if kind == "poem" { return poemLines.filter { !$0.isEmpty }.map { Format.bare($0) } }
        if kind == "text" { return Format.words(body).flatMap { Note.sentences($0) } }
        return list.items.map { $0.name }
    }
    var words: Int { Format.words(body).joined(separator: " ").split(whereSeparator: { $0 == " " || $0 == "\n" }).count }
    var plainText: String {
        if isWritten { return title + "\n" + (kind == "poem" ? body : Format.plain(body)) }
        return title + "\n" + list.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name + ($0.qty.map { " (" + $0 + ")" } ?? "") }.joined(separator: "\n")
    }
    static func sentences(_ p: String) -> [String] {
        var out: [String] = []; var cur = ""
        for ch in p {
            cur.append(ch)
            if ".!?".contains(ch) { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = "" }
        }
        let rest = cur.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { out.append(rest) }
        return out
    }
}

/// A home for stacks, one level above them.
struct Shelf: Codable, Hashable { var name: String; var stacks: [String] = [] }
/// Choosing the shelf for some stacks, or the stacks for a shelf.
enum Shelving: Identifiable, Hashable {
    case stacks([String]), shelf(String)
    var id: Self { self }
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
    /// The New note button and the white that grows out of it.
    var compose = Compose.idle
    /// Finished phrases said into a new note, before it is written.
    var spoken: [String] = []
    /// A title said into the New note button ("the title of this note is poems"), for the note that is coming.
    var spokenTitle: String?
    /// The step the app was on if it closed unexpectedly last time. Shown in Settings.
    var lastCrash = ""
    var lastTiming: Timing?
    /// What just changed in the open note, in a few words, for the pill beside the mic. Empty when there is nothing to undo.
    var change = ""
    var lastNote = ""
    var tick = 0
    var warn = 0
    var turns = 0
    var modelStatus = "checking the on-device model"
    /// Where the app is. Voice commands move this as well as taps.
    var path: [Route] = []
    var searchQuery = ""
    /// Talking to Search: the words go to it, and never into a note.
    var asking = false
    /// "Stop too?" was just asked, after a lone leaving word was written into a poem or a text.
    var stopOffered = false
    /// Finished phrases said to Search.
    var asked: [String] = []
    /// An item was ticked by hand.
    var ticked = 0
    /// The page each open note grew out of. A note opened by voice grew out of nothing and simply slides in.
    var grewFrom: [String: String] = [:]
    /// The stack whose picture is in the air, where each open one came from, and how far down its place is on its own page.
    var flight: Flight?
    private var cameFrom: [String: CGPoint] = [:]
    var slotTop: CGFloat = 105

    func growNote(_ id: String, from page: String) {
        grewFrom[id] = page
        quiet()
        path.append(.note(id))
    }

    func openStack(_ name: String, from spot: CGPoint?, calm: Bool) {
        cameFrom[name] = calm ? nil : spot
        if let spot, !calm { flight = Flight(name: name, from: spot) }
        quiet()
        path.append(.folder(name))
    }

    /// What was said on the last page stays there.
    private func quiet() { change = ""; lastNote = ""; transcript = "" }

    /// Back was tapped on a stack's page: its picture goes home the way it came.
    func closeStack(_ name: String) {
        if let spot = cameFrom[name] { flight = Flight(name: name, from: spot, back: true) }
        cameFrom[name] = nil
    }

    /// Notes whose title is being thought of.
    var naming: Set<String> = []
    var shelves: [Shelf] = UserDefaults.standard.data(forKey: "shelves").flatMap { try? JSONDecoder().decode([Shelf].self, from: $0) } ?? []
    var showNewShelf = false
    var shelving: Shelving?
    @ObservationIgnored var waits: [String: Task<Void, Never>] = [:]
    /// What a list was before it was given a format, so that can be taken back.
    @ObservationIgnored var wasList: [String: (list: ListState, body: String)] = [:]

    /// What each spoken request changed, so that it goes back in one step.
    @ObservationIgnored var steps: [Step] = []
    /// The last thing said, and the last thing added, ticked or written, so that "it" and "and eggs" mean something.
    @ObservationIgnored var saidLast: (text: String, at: Date)?
    @ObservationIgnored var touched: (what: Book.Touch, at: Date)?

    var history: [String: [ListState]] = [:]
    var bodyHistory: [String: [String]] = [:]
    let speech = SpeechEngine()
    let intent = IntentEngine()

    var openNote: Note? { notes.first { $0.id == openNoteId } }
    /// Folders the person made that may still be empty.
    var extraFolders: [String] = UserDefaults.standard.stringArray(forKey: "folders") ?? []
    func saveStacks() { saveFolders(); saveFolderFacts() }
    private func saveFolders() { UserDefaults.standard.set(extraFolders, forKey: "folders") }

    /// Every folder, newest first by its most recently changed note.
    var folders: [(name: String, count: Int)] {
        var count: [String: Int] = [:]
        var latest: [String: Date] = [:]
        for n in notes where !n.folder.isEmpty {
            count[n.folder, default: 0] += 1
            latest[n.folder] = max(latest[n.folder] ?? .distantPast, n.updatedAt)
        }
        for f in extraFolders where count[f] == nil { count[f] = 0; latest[f] = .distantPast }
        // A folder just made shows first, even while it is empty.
        for (f, t) in made where count[f] != nil { latest[f] = max(latest[f] ?? .distantPast, Date(timeIntervalSince1970: t)) }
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

    func addFolder(_ name: String, band: Int? = nil) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !folders.contains(where: { $0.name.lowercased() == n.lowercased() }) else { return }
        extraFolders.append(n)
        saveFolders()
        // The band on a folder's stack sits in one of five places, picked at random once and kept.
        bands[n] = band ?? Int.random(in: 0..<Self.bandPositions.count)
        UserDefaults.standard.set(bands, forKey: "bands")
        made[n] = Date.now.timeIntervalSince1970
        UserDefaults.standard.set(made, forKey: "made")
    }

    // MARK: folders as banded stacks

    static let bandPositions = [56, 76, 96, 116, 128]
    var bands: [String: Int] = (UserDefaults.standard.dictionary(forKey: "bands") as? [String: Int]) ?? [:]
    /// When each folder was made.
    var made: [String: Double] = (UserDefaults.standard.dictionary(forKey: "made") as? [String: Double]) ?? [:]

    /// Where the band sits for this folder, in points from the top of the 160pt drawing.
    func bandOf(_ name: String) -> Int {
        if let b = bands[name] { return Self.bandPositions[abs(b) % Self.bandPositions.count] }
        var h: UInt32 = 0
        for u in name.unicodeScalars { h = h &* 31 &+ u.value }
        return Self.bandPositions[Int(h % UInt32(Self.bandPositions.count))]
    }

    /// The day a folder last changed, or nil when it is empty.
    func lastChanged(_ folder: String) -> Date? { notesIn(folder).first?.updatedAt ?? made[folder].map { Date(timeIntervalSince1970: $0) } }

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

    /// Folders are selected by name on the All folders page.
    var selectedFolders: Set<String> = []
    /// A name to start the New folder sheet with. Only the screenshot launches set it.
    var newFolderName = ""

    func toggleFolder(_ name: String) {
        if selectedFolders.contains(name) { selectedFolders.remove(name) } else { selectedFolders.insert(name) }
    }

    /// Removes folders and every note inside them.
    func deleteFolders() {
        notes.removeAll { selectedFolders.contains($0.folder) }
        extraFolders.removeAll { selectedFolders.contains($0) }
        for f in selectedFolders { bands[f] = nil; made[f] = nil }
        for i in shelves.indices { shelves[i].stacks.removeAll { selectedFolders.contains($0) } }
        saveShelves()
        saveFolders(); saveFolderFacts()
        selectedFolders = []
        editing = false
        save()
    }

    @discardableResult
    func renameFolder(_ from: String, to: String) -> Bool {
        let name = to.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != from, !folders.contains(where: { $0.name.lowercased() == name.lowercased() }) else { return false }
        for i in notes.indices where notes[i].folder == from { notes[i].folder = name }
        if let i = extraFolders.firstIndex(of: from) { extraFolders[i] = name }
        if let b = bands[from] { bands[name] = b; bands[from] = nil }
        if let m = made[from] { made[name] = m; made[from] = nil }
        for i in shelves.indices { shelves[i].stacks = shelves[i].stacks.map { $0 == from ? name : $0 } }
        saveShelves()
        saveFolders(); saveFolderFacts()
        selectedFolders = []
        editing = false
        save()
        return true
    }

    private func saveFolderFacts() {
        UserDefaults.standard.set(bands, forKey: "bands")
        UserDefaults.standard.set(made, forKey: "made")
    }

    /// What was said goes straight into a text note or a poem, or changes how it looks: "new heading, food", "put these in a table".
    @discardableResult
    func say(_ noteId: String, _ said: String) -> String {
        guard let n = notes.first(where: { $0.id == noteId }) else { return "" }
        let body = n.body, poem = n.kind == "poem"
        let t = said.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = t.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!?,"))
        if ["undo", "undo that", "undo it", "take that back", "take it back", "bring that back", "bring it back"].contains(lower) {
            let had = !(bodyHistory[noteId] ?? []).isEmpty
            undoLast(noteId)
            return had ? "Undone" : ""
        }
        let ends = body.replacingOccurrences(of: "\n+$", with: "", options: .regularExpression)
        let c: Format.Change
        if ["new paragraph", "next paragraph", "new verse", "next verse", "new stanza", "next stanza"].contains(lower) {
            c = Format.Change(body.isEmpty ? body : ends + "\n\n", poem ? "New verse" : "New paragraph")
        } else if ["delete that", "remove that", "scratch that", "delete the last line", "remove the last line", "scratch the last line", "delete the last sentence", "remove the last sentence", "delete the last one", "remove the last one"].contains(lower) {
            c = Format.Change(Self.withoutLast(body, poem: poem), "Removed the last line")
        } else if poem {
            c = Format.Change(body.isEmpty || body.hasSuffix("\n\n") ? body + t : body + "\n" + t, "Added “\(t)”")
        } else {
            let others = notes.filter { $0.id != noteId }.map(\.title)
            c = Format.command(body, t, titles: others) ?? Format.goOn(body, t)
        }
        apply(c, to: noteId)
        return c.note
    }

    static func withoutLast(_ body: String, poem: Bool) -> String { Format.withoutLast(body, poem: poem) }

    // MARK: sample notes and test launches

    /// Sample notes that match the design boards, for screenshots and first looks.
    func seedDemo() {
        let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        notes = Demo.notes.map { d in
            var n = Note(title: d.title, folder: d.folder, list: ListState(title: d.title, items: d.items.map { Item(name: $0.0, checked: $0.1) }), kind: d.kind, body: d.body)
            n.updatedAt = d.days == 0 ? Date.now.addingTimeInterval(Double(d.order - 4) * 60) : noon.addingTimeInterval(-Double(d.days) * 86400 + Double(d.order) * 60)
            n.pinned = d.pinned
            return n
        }
        extraFolders = Demo.folders.map { $0.0 }
        bands = Dictionary(uniqueKeysWithValues: Demo.folders.map { ($0.0, $0.1) })
        made = [:]
        saveFolders(); saveFolderFacts()
        history = [:]; bodyHistory = [:]
        save()
    }

    /// Test launches: "-screen allFolders" (or folder, folderList, recent, recentList, newFolder, edit, home,
    /// foldersEdit, noteText, notePoem, makeFolder) loads the sample notes and opens that screen, so each one can be photographed.
    func applyLaunchScreen() {
        guard let screen = UserDefaults.standard.string(forKey: "screen") else { return }
        // Film launches use the small demo set the older walks were written against; "months" uses the seven months.
        if screen == "months" { if !hasMonths { notes = []; extraFolders = ["Inbox"]; shelves = []; bands = [:]; made = [:]; fillMonths() } }
        else if !notes.contains(where: { $0.title == "Evening pages 1" }) { clearMonths(); seedDemo() }
        let d = UserDefaults.standard
        func note(_ title: String) -> [Route] {
            guard let n = notes.first(where: { $0.title == title }) else { return [] }
            return [Route.note(n.id)]
        }
        switch screen {
        case "allFolders": path = [.folders]
        case "folder": d.set(true, forKey: "folderAsGrid"); path = [.folder("Lists")]
        case "folderList": d.set(false, forKey: "folderAsGrid"); path = [.folder("Lists")]
        case "recent": d.set(true, forKey: "recentAsGrid"); path = [.recent]
        case "recentList": d.set(false, forKey: "recentAsGrid"); path = [.recent]
        case "newFolder": path = []; newFolderName = "Recipes"; showNewFolder = true
        case "edit": path = []; editing = true
        case "foldersEdit": path = [.folders]; editing = true; selectedFolders = ["Poems"]
        case "noteText": path = note("Call notes")
        case "notePoem": path = note("The walk home")
        case "makeFolder": addFolder("Garden"); path = [.folders]
        case "months": path = []
        case "formats": seedFormats(); path = note("Sunday service")
        case "formatLists": seedFormats(); path = note("Album night")
        case "table": seedFormats(); path = note("TTG notes")
        case "shelves", "allShelves", "shelf":
            _ = addShelf("Home"); _ = addShelf("Work")
            shelve(["Hungkee", "Inbox"], on: "Work"); shelve(["Lists", "Poems"], on: "Home")
            path = screen == "shelves" ? [] : screen == "shelf" ? [.shelf("Home")] : [.shelves]
        default: path = []
        }
    }

    func pinSelected(_ on: Bool) {
        for i in notes.indices where selected.contains(notes[i].id) && notes[i].pinned != on {
            // Home holds three pins.
            if on && notes.filter({ $0.pinned }).count >= 3 { warn += 1; break }
            notes[i].pinned = on
        }
        selected = []; editing = false
        save()
    }

    func moveSelected(to folder: String) {
        for i in notes.indices where selected.contains(notes[i].id) { notes[i].folder = folder }
        selected = []; editing = false
        save()
    }

    /// Every note as plain text, one after another.
    var exportText: String { notes.sorted { $0.updatedAt > $1.updatedAt }.map { "# " + $0.plainText }.joined(separator: "\n\n") }

    var exportFiles: [ExportZip.File] { notes.map { ExportZip.File(folder: $0.folder, name: $0.title, text: $0.plainText) } }

    @discardableResult
    func addNote(in folder: String, title: String? = nil, kind: String = "list") -> Note {
        let mine = title != nil
        let title = title ?? (kind == "poem" ? "New poem" : kind == "text" ? "New note" : "New list")
        var note = Note(title: title, folder: folder, list: ListState(title: title, grouped: kind == "list" && Prefs.sorted), kind: kind)
        if mine { note.named = "me" }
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

    func move(_ id: String, to folder: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }), notes[i].folder != folder else { return }
        notes[i].folder = folder
        lastNote = "Moved to \(folder)"; change = ""
        save()
        tick += 1
    }

    func delete(_ id: String) {
        notes.removeAll { $0.id == id }
        history[id] = nil
        save()
    }

    func deleteAll() {
        steps = []; saidLast = nil; touched = nil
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
        change = (notes[i].list.items[j].checked ? "Ticked " : "Unticked ") + notes[i].list.items[j].name
        save()
        ticked += 1
    }

    func undoLast(_ id: String) {
        change = ""; transcript = ""; lastNote = ""
        if stepIsLast(id.isEmpty ? nil : id) { stepBack(); tick += 1; return }
        if let i = notes.firstIndex(where: { $0.id == id }), let was = wasList[id], notes[i].body == was.body {
            wasList[id] = nil; bodyHistory[id] = nil
            notes[i].kind = "list"; notes[i].body = ""; notes[i].list = was.list
            save()
            tick += 1
            return
        }
        if let i = notes.firstIndex(where: { $0.id == id }), notes[i].isWritten {
            guard var b = bodyHistory[id], let prev = b.popLast() else { warn += 1; return }
            notes[i].body = prev
            bodyHistory[id] = b
            save()
            tick += 1
            return
        }
        guard let i = notes.firstIndex(where: { $0.id == id }), var h = history[id], let prev = h.popLast() else { warn += 1; return }
        notes[i].list = prev
        history[id] = h
        save()
        tick += 1
    }

    // MARK: boot and persistence

    private var file: URL { URL.documentsDirectory.appending(path: "notes.json") }
    private var logFile: URL { URL.documentsDirectory.appending(path: "sessions.jsonl") }

    /// The notes are there from the very first frame.
    init() { load() }

    func boot() async {
        watchForInterruptions()
        load()
        // A new phone starts full: seven months of example notes, which Settings can take away again.
        if notes.isEmpty, !UserDefaults.standard.bool(forKey: "examplesSeen") {
            UserDefaults.standard.set(true, forKey: "examplesSeen")
            if extraFolders.isEmpty { extraFolders = ["Inbox"]; saveFolders() }
            fillMonths()
        }
        applyLaunchScreen()
        if let c = UserDefaults.standard.string(forKey: "crumb"), !c.isEmpty { lastCrash = c; crumb("") }
        // The language model is checked even when speech setup fails, so one
        // problem never hides the other.
        Task { modelStatus = await intent.prepare() }
        await readySpeech()
    }

    func load() {
        guard let data = try? Data(contentsOf: file), let n = try? JSONDecoder().decode([Note].self, from: data) else { return }
        notes = n
    }

    func save() {
        if let data = try? JSONEncoder().encode(notes) { try? data.write(to: file, options: .atomic) }
    }

    func open(_ note: Note) { openNoteId = note.id; change = "" }

    // MARK: the loop

    /// The mic is a switch: tap to start, tap again to stop. Words are written while the person is still talking.
    func micTap() {
        switch phase {
        case .idle: startListening()
        case .listening: stopListening()
        case .booting: listenWhenReady = true
        case .error:
            // Setup failed earlier (no permission yet, no network): a tap tries again.
            phase = .booting
            listenWhenReady = true
            Task { await readySpeech() }
        default: break
        }
    }

    /// Set by a cancel, until listening starts again.
    private var discard = false

    /// The mic was tapped before speech was ready; start as soon as it is.
    var listenWhenReady = false

    func readySpeech() async {
        do {
            try await speech.prepare()
            phase = .idle
            if listenWhenReady { listenWhenReady = false; startListening() }
        } catch {
            listenWhenReady = false
            phase = .error(error.localizedDescription)
            composeFailed()
        }
    }

    // Kept for the hold gesture on older call sites.
    func pressDown() { if phase == .idle { startListening() } }
    func pressUp() { if phase == .listening { stopListening() } }

    private var startTask: Task<Void, Never>?
    private var queue: [String] = []
    private var draining = false

    func startListening() {
        guard phase == .idle else { return }
        discard = false
        transcript = ""; liveTranscript = ""; lastNote = ""
        phase = .listening
        crumb("listen-start")
        startTask = Task {
            do {
                try await speech.start(
                    onLive: { [weak self] live in self?.liveTranscript = live },
                    onSegment: { [weak self] said in self?.heard(said) },
                    onFail: { [weak self] why in self?.speechFailed(why) })
                // The microphone is running: this is the moment to feel it.
                if phase == .listening && Prefs.buzzes { startTap.impactOccurred() }
                crumb("listening:\(speech.engineName)")
            } catch {
                crumb("")
                phase = .error("Mic: \(error.localizedDescription)")
                composeFailed()
                try? await Task.sleep(for: .seconds(3))
                if case .error = phase { phase = .idle }
            }
        }
    }

    /// The recogniser gave up while the mic was on. Say so, then let the button be tried again.
    func speechFailed(_ why: String) {
        guard phase == .listening else { return }
        Task {
            let rest = await stopSpeech()
            if compose == .hear, !rest.isEmpty { spoken.append(rest) }
            liveTranscript = ""
            crumb("")
            phase = .error("Speech stopped: \(why)")
            composeFailed()
            try? await Task.sleep(for: .seconds(4))
            if case .error = phase { phase = .idle }
        }
    }

    func stopListening() {
        guard phase == .listening else { return }
        phase = .transcribing
        Task {
            await startTask?.value
            guard phase == .transcribing else { return }
            crumb("listen-stop")
            let rest = await stopSpeech()
            liveTranscript = ""
            if !rest.isEmpty { heard(rest) }
            while draining || !queue.isEmpty { try? await Task.sleep(for: .milliseconds(40)) }
            crumb("")
            phase = .idle
        }
    }

    /// A finished phrase, spoken or typed. Phrases are handled one at a time, in order.
    func heard(_ said: String) {
        let t = said.trimmingCharacters(in: .whitespacesAndNewlines)
        // The recogniser hands over its last words a moment after it is told to stop. After a cancel they are not wanted.
        guard !t.isEmpty, !discard else { return }
        if asking { asked.append(t); return }
        // Said into the New note button: keep the words on the white until the talking is done. "Stop" alone ends it.
        if compose == .hear {
            if Leaving.word(in: t) != nil { composeFinish(); return }
            // An order ("open a new note", "open music", "go home") is carried out at once, while the mic stays on.
            // Whatever was said before it becomes its own note first.
            if let cmd = AppCommands.parse(t) {
                // A title names the note that is coming; it is not an order to carry out now.
                if case .renameNote(let title) = cmd { spokenTitle = title; return }
                if !spoken.isEmpty { _ = keepSpoken(open: false) }
                compose = .idle
                let out = perform(cmd)
                transcript = t; lastNote = out.note; lastTiming = nil; change = ""
                if out.ok { tick += 1 } else { warn += 1 }
                return
            }
            spoken.append(t); return
        }
        // A leaving word on its own ends the talk. After "Stop too?" a yes ends it as well.
        let offered = stopOffered
        stopOffered = false
        if offered, Leaving.isYes(t) { lastNote = "Stopped"; change = ""; stopListening(); return }
        if Leaving.word(in: t) != nil {
            if let id = currentNoteId, let n = notes.first(where: { $0.id == id }), n.isWritten, !n.body.isEmpty {
                // Could be a line of the poem: write it, and ask.
                _ = say(id, t)
                stopOffered = true
                lastNote = "Stop too?"; lastTiming = nil
                tick += 1
                return
            }
            lastNote = "Stopped"; change = ""; lastTiming = nil
            stopListening()
            return
        }
        queue.append(t)
        guard !draining else { return }
        draining = true
        Task {
            while !queue.isEmpty {
                let next = queue.removeFirst()
                crumb("handle")
                await handle(next)
            }
            draining = false
        }
    }

    /// A last-step note kept on disk. If the app dies mid-step, the next launch can say where.
    func crumb(_ step: String) { UserDefaults.standard.set(step, forKey: "crumb") }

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
            return (true, "Recent notes")
        case .open(let spoken):
            if let f = AppCommands.resolve(spoken, in: folders.map { $0.name }) {
                path = [.folder(f)]
                return (true, "Opened \(f)")
            }
            let shelfName = spoken.hasSuffix(" shelf") ? String(spoken.dropLast(6)) : spoken.hasSuffix(" case") ? String(spoken.dropLast(5)) : spoken
            if let s = AppCommands.resolve(shelfName, in: shelves.map(\.name)), spoken.hasSuffix(" shelf") || spoken.hasSuffix(" case") || AppCommands.resolve(spoken, in: notes.map(\.title)) == nil {
                path = [.shelf(s)]
                return (true, "Opened \(s)")
            }
            let byNewest = notes.sorted { $0.updatedAt > $1.updatedAt }
            if let t = AppCommands.resolve(spoken, in: byNewest.map { $0.title }), let n = byNewest.first(where: { $0.title == t }) {
                grewFrom[n.id] = nil
                path = [.note(n.id)]
                return (true, "Opened \(n.title)")
            }
            return (false, "Nothing called “\(spoken)”")
        case .newFolder(let name):
            addFolder(name)
            path = [.folder(AppCommands.resolve(name, in: folders.map { $0.name }) ?? name)]
            return (true, "Made the stack \(name)")
        case .newList(let title, let folder):
            var target = currentFolder ?? Prefs.home
            if let folder {
                if let f = AppCommands.resolve(folder, in: folders.map { $0.name }) { target = f }
                else { addFolder(folder); target = folder }
            }
            let n = addNote(in: target, title: title)
            path.append(.note(n.id))
            return (true, target.isEmpty ? "New list" : "New list in \(target)")
        case .newNote(let kind, let title, let folder):
            var target = currentFolder ?? Prefs.home
            if let folder {
                if let f = AppCommands.resolve(folder, in: folders.map { $0.name }) { target = f }
                else { addFolder(folder); target = folder }
            }
            let n = addNote(in: target, title: title, kind: kind)
            path.append(.note(n.id))
            return (true, "New \(kind == "poem" ? "poem" : "note")" + (target.isEmpty ? "" : " in \(target)"))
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
            guard let id = currentNoteId else { return (false, "Open a note first") }
            setTitle(id, title)
            return (true, "Renamed to \(title)")
        case .shelves:
            path = [.shelves]
            return (true, "Cases")
        case .newShelf(let name):
            let n = addShelf(name)
            path = [.shelf(n)]
            return (true, "Made the case \(n)")
        case .shelve(let stack, let shelf):
            let which = stack.map { AppCommands.resolve($0, in: folders.map { $0.name }) } ?? currentFolder
            guard let which else { return (false, stack.map { "No stack called “\($0)”" } ?? "Open a stack first") }
            let to = AppCommands.resolve(shelf, in: shelves.map(\.name)) ?? addShelf(shelf)
            shelve([which], on: to)
            return (true, "\(which) is in \(to)")
        case .search(let q):
            searchQuery = q
            questions += 1
            if path.last != .search { path.append(.search) }
            return (true, "Searching for “\(q)”")
        }
    }

    /// Carry out one phrase: an app command, or words for the note on screen (or a fresh note).
    func handle(_ said: String) async {
        transcript = said; lastNote = ""
        // What is always said the same way is done at once. Everything else is asked of the cloud, which sees what is on screen.
        var out = atOnce(said)
        if out == nil { out = await think(said) }
        if let out {
            lastNote = out.ask ?? out.note; lastTiming = nil
            turns += 1
            if out.ok { tick += 1 } else { warn += 1 }
            return
        }
        // Long talk, or no connection: the app's own rules.
        if let there = addTo(said, except: currentNoteId) {
            change = ""; lastTiming = nil
            lastNote = "Added to \(notes.first { $0.id == there }?.title ?? "it")"
            tick += 1
            return
        }
        if let cmd = AppCommands.parse(said) {
            let outcome = perform(cmd)
            lastNote = outcome.note
            lastTiming = nil
            if outcome.ok { tick += 1 } else { warn += 1 }
            return
        }
        let noteId: String
        if let id = currentNoteId { noteId = id }
        else {
            let fresh = addNote(in: currentFolder ?? Prefs.home)
            noteId = fresh.id
            path.append(.note(fresh.id))
        }
        guard let idx = notes.firstIndex(where: { $0.id == noteId }) else { return }
        let note = notes[idx]
        if note.isWritten {
            lastNote = say(note.id, said)
            nameSoon(note.id)
            lastTiming = Timing(sttMs: 0, totalMs: 0, source: .code)
            turns += 1
            tick += 1
            return
        }
        let before = note.list
        let hist = history[note.id] ?? []
        crumb("pipeline")
        let result = await Pipeline.handle(said, state: before, history: hist, intent: intent, sttMs: 0)
        crumb("apply")
        // The list may have moved while the model was thinking; find the note again.
        guard let at = notes.firstIndex(where: { $0.id == noteId }) else { return }
        notes[at].list = result.result.state
        notes[at].updatedAt = .now
        history[note.id] = result.result.history
        lastTiming = result.timing
        lastNote = result.note
        change = result.result.applied.compactMap { Self.told($0) }.last ?? ""
        turns += 1
        save()
        nameSoon(noteId)
        log(before: before, result: result, said: said)
        if result.result.applied.contains(where: { $0.kind != "noop" }) { tick += 1 } else { warn += 1 }
        crumb("listening")
    }

    /// One change to a list, said back in a few words.
    static func told(_ op: Op) -> String? { Ops.told(op) }

    /// A typed line goes into the note as it is. Only clear list commands ("tick milk") are carried out.
    func typed(_ line: String, in noteId: String) {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = notes.firstIndex(where: { $0.id == noteId }) else { return }
        if notes[i].isWritten { lastNote = say(noteId, t); tick += 1; return }
        let ops = Router.route(t, pointers: Pointers(notes[i].list.items)) ?? Router.route("add " + t) ?? [.add([NewItem(name: t)])]
        let hist = history[noteId] ?? []
        let r = Ops.apply(ops, to: notes[i].list, history: hist)
        notes[i].list = r.state
        notes[i].updatedAt = .now
        change = r.applied.compactMap { Self.told($0) }.last ?? ""
        history[noteId] = r.history
        save()
        tick += 1
    }

    /// Leaving a note that was just made and never written in leaves nothing behind.
    func dropIfUntouched(_ id: String) {
        listenWhenReady = false
        nameSoon(id, 0.3)
        guard freshId == id, phase != .listening, phase != .transcribing else { return }
        freshId = nil
        if let n = notes.first(where: { $0.id == id }), n.list.items.isEmpty, n.body.isEmpty { notes.removeAll { $0.id == id }; save() }
    }
    var freshId: String?

    /// One short, firm tap in the hand, for the moment recording has begun.
    private let startTap = UIImpactFeedbackGenerator(style: .rigid)

    /// A finger is on the mic: get the audio session and the tap ready so neither is late.
    func warmMic() {
        startTap.prepare()
        if phase == .idle { speech.warm() }
    }

    /// Turning the recogniser off never takes longer than three seconds, whatever state it is in.
    func stopSpeech() async -> String {
        let live = liveTranscript
        return await withCheckedContinuation { (c: CheckedContinuation<String, Never>) in
            var done = false
            Task { let r = await speech.stop(); if !done { done = true; c.resume(returning: r) } }
            Task { try? await Task.sleep(for: .seconds(3)); if !done { done = true; c.resume(returning: live) } }
        }
    }

    // MARK: Search

    /// Goes up each time Search is asked something, so the answers know there is a new question.
    var questions = 0

    /// Start listening for Search, with the same circle as a new note.
    func seek() {
        guard compose == .idle else { return }
        handsFree = phase != .idle
        transcript = ""; lastNote = ""
        compose = .ask
        askStart()
    }

    /// The finger came up after a hold.
    func askLetGo() {
        guard compose == .ask else { return }
        if handsFree && phase != .listening { return }
        askDone()
    }

    func askDone() {
        guard compose == .ask, !finishing else { return }
        finishing = true
        Task {
            let heard = await askStop()
            finishing = false
            if compose == .ask { answer(heard, keys: false) }
        }
    }

    /// Never mind the voice: the answers page, with the keyboard up.
    func askType() {
        guard compose == .ask else { return }
        hush()
        answer("", keys: true)
    }

    func askCancel() {
        guard compose == .ask else { return }
        compose = .idle
        hush()
    }

    /// The answers come up under the white. Asked again from the answers, the white goes back into the button.
    private func answer(_ heard: String, keys: Bool) {
        guard keys || !heard.isEmpty else { compose = .idle; return }
        searchQuery = heard; questions += 1
        wantsKeyboard = keys
        if path.last == .search { compose = .idle; return }
        handOver(.search)
    }

    private func askStart() {
        asked = []; liveTranscript = ""
        asking = true
        if phase != .listening { micTap() }
    }

    /// Stop asking. What was heard, or nothing.
    private func askStop() async -> String {
        listenWhenReady = false
        if phase == .listening { stopListening() }
        while phase == .transcribing || phase == .thinking { try? await Task.sleep(for: .milliseconds(30)) }
        asking = false
        let all = asked.joined(separator: " ")
        asked = []; liveTranscript = ""
        return all
    }

    private func hush() {
        listenWhenReady = false
        guard asking else { return }
        discard = true
        Task { _ = await askStop() }
    }

    // MARK: the New note button

    var wantsKeyboard = false
    /// Listening was asked for before the phone had allowed the mic, so letting go does not end it.
    private var handsFree = false
    /// Listening began straight from the resting button, by a hold.
    var heldFromRest = false

    func composeOpen() { guard compose == .idle else { return }; compose = .open }

    func composeListen() {
        guard compose == .idle || compose == .open else { return }
        heldFromRest = compose == .idle
        spoken = []; spokenTitle = nil; liveTranscript = ""
        handsFree = phase != .idle
        compose = .hear
        if phase == .transcribing || phase == .thinking {
            // The last talk is still being put away. Start the moment that is done.
            Task {
                while phase == .transcribing || phase == .thinking { try? await Task.sleep(for: .milliseconds(40)) }
                if compose == .hear, phase == .idle { startListening() }
            }
        } else if phase != .listening { micTap() }
    }

    /// The finger came up after a hold.
    func composeLetGo() {
        guard compose == .hear else { return }
        if handsFree && phase != .listening { return }
        composeFinish()
    }

    private var finishing = false

    /// Done talking: the words become a note, or Home comes back when there were none.
    func composeFinish() {
        guard compose == .hear else { return }
        listenWhenReady = false
        guard !finishing else { return }
        guard phase == .listening else { settle(); return }
        phase = .transcribing
        finishing = true
        Task {
            defer { finishing = false }
            await startTask?.value
            if phase == .transcribing {
                let rest = await stopSpeech()
                if !rest.isEmpty { spoken.append(rest) }
                liveTranscript = ""
                crumb("")
                phase = .idle
            }
            if compose == .hear { await place() }
        }
    }

    /// A tap outside: nothing is kept.
    func composeCancel() {
        guard compose == .open || compose == .hear else { return }
        listenWhenReady = false
        let was = phase
        compose = .idle
        spoken = []; spokenTitle = nil
        guard was == .listening else { return }
        discard = true
        phase = .transcribing
        Task {
            await startTask?.value
            _ = await stopSpeech()
            liveTranscript = ""; spoken = []
            crumb("")
            if phase == .transcribing { phase = .idle }
        }
    }

    /// The mic could not start, or gave up. What was already heard is kept; otherwise Home comes back with the reason.
    func composeFailed() {
        if compose == .ask { askType(); return }
        guard compose == .hear else { return }
        settle()
    }

    /// The pen: the same new note, with the keyboard up.
    func composePen() {
        guard compose == .open else { return }
        let n = addNote(in: currentFolder ?? Prefs.home)
        freshId = n.id
        wantsKeyboard = true
        handOver(.note(n.id))
    }

    func settle() {
        let said = spoken.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        spoken = []
        guard !said.isEmpty || spokenTitle != nil else { compose = .idle; return }
        transcript = ""
        let whole = said.joined(separator: " ")
        // "Open lists", "new poem": the button also takes orders. A title is kept for the note, below.
        if let cmd = AppCommands.parse(whole), { if case .renameNote = cmd { return false }; return true }() {
            let out = perform(cmd)
            transcript = whole; lastNote = out.note; lastTiming = nil; change = ""
            if out.ok { tick += 1 } else { warn += 1 }
            compose = .idle
            return
        }
        // "In my TTG notes, add…": it goes there, and that note opens to show it.
        if let there = addTo(whole) {
            let what = change
            tick += 1
            handOver(.note(there))
            Task { try? await Task.sleep(for: .milliseconds(420)); change = what }
            return
        }
        let n = keepSpoken(said)
        handOver(.note(n.id))
    }

    /// What was said into the New note button becomes a note: a list when it was things to get or do, otherwise the words as they were.
    @discardableResult
    func keepSpoken(_ given: [String]? = nil, open: Bool = true) -> Note {
        var said = given ?? spoken.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if given == nil { spoken = [] }
        // A title said along the way names the note and is not written into it. One called "poems" is a poem.
        var title = spokenTitle; spokenTitle = nil
        said = said.filter { p in
            if case .renameNote(let t)? = AppCommands.parse(p) { title = t; return false }
            return true
        }
        let poem = title?.lowercased().contains("poem") == true
        var list = ListState(title: "New list"), hist: [ListState] = []
        var isList = !poem
        for p in said where isList {
            guard Format.command("", p) == nil, let ops = Router.route(p, pointers: Pointers(list.items)) else { isList = false; break }
            let r = Ops.apply(ops, to: list, history: hist)
            list = r.state; hist = r.history
        }
        let n = addNote(in: currentFolder ?? Prefs.home, title: title, kind: isList && !list.items.isEmpty ? "list" : poem ? "poem" : "text")
        list.grouped = n.list.grouped
        if n.kind == "list", let i = notes.firstIndex(where: { $0.id == n.id }) { notes[i].list = list; history[n.id] = hist; save() }
        else { for p in said { _ = say(n.id, p) } }
        change = ""
        if open { freshId = n.id }
        tick += 1
        // The title comes a moment after the note is there, unless it was given.
        if title == nil { nameSoon(n.id, 0.7) }
        return n
    }

    private var pageName: String {
        switch path.last {
        case .folder(let name)?: return "stack:" + name + ":"
        case .recent?: return "recent:"
        default: return "home:"
        }
    }

    /// The white turns to paper, then the note is simply there on it, so nothing slides or flashes.
    func handOver(_ next: Route) {
        // It goes back into its own small page on the screen it was made from.
        if case .note(let id) = next { grewFrom[id] = pageName }
        compose = .solid
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { path.append(next) }
            try? await Task.sleep(for: .milliseconds(400))
            withTransaction(t) { compose = .idle }
        }
    }

    /// A phone call, or leaving the app, ends listening and keeps what was said.
    func interrupted() {
        if compose == .hear { composeFinish() } else if compose == .ask { askDone() } else if phase == .listening { stopListening() }
    }

    private var watching = false
    private func watchForInterruptions() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in self?.interrupted() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.interrupted() }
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
        guard let data = try? JSONEncoder().encode(turn) else { return }
        writeLog(data)
    }

    func writeLog(_ line: Data) {
        let data = line + Data([0x0A])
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
