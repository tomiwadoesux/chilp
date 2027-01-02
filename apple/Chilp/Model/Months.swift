import Foundation
import ChilpCore

/// Seven months of made-up notes (months.json, written by scripts/gen-months.py), to see the app full. They go in next to
/// the person's own notes and come out again without touching them: every one of them has an id that starts with "ex-".
struct Months: Decodable {
    struct N: Decodable { var t: String; var s: String; var k: String; var d: Int; var h: Double; var b: String?; var i: [I]?; var p: Bool }
    /// A line of a list: its words, and 1 when it is ticked.
    struct I: Decodable {
        var name: String, on: Bool
        init(from d: Decoder) throws { var c = try d.unkeyedContainer(); name = try c.decode(String.self); on = try c.decode(Int.self) == 1 }
    }
    struct Stack: Decodable {
        var name: String, band: Int
        init(from d: Decoder) throws { var c = try d.unkeyedContainer(); name = try c.decode(String.self); band = try c.decode(Int.self) }
    }
    struct On: Decodable {
        var name: String, stacks: [String]
        init(from d: Decoder) throws { var c = try d.unkeyedContainer(); name = try c.decode(String.self); stacks = try c.decode([String].self) }
    }
    var stacks: [Stack], shelves: [On], notes: [N]

    static func read() -> Months? {
        Bundle.main.url(forResource: "months", withExtension: "json").flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Months.self, from: $0) }
    }
}

extension AppModel {
    var hasMonths: Bool { notes.contains { $0.id.hasPrefix("ex-") } }

    func fillMonths() {
        guard !hasMonths, let all = Months.read() else { return }
        let today = Calendar.current.startOfDay(for: .now)
        var pins = 3 - notes.filter(\.pinned).count
        let made: [Note] = all.notes.enumerated().map { i, d in
            let items = (d.i ?? []).map { Item(name: $0.name, checked: $0.on) }
            var n = Note(title: d.t, folder: d.s, list: ListState(title: d.t, items: items), kind: d.k, body: d.b ?? "")
            n.id = "ex-\(i)"
            n.named = "me"
            n.updatedAt = d.d == 0 ? Date.now.addingTimeInterval(d.h * 3600) : (Calendar.current.date(byAdding: .day, value: -d.d, to: today) ?? today).addingTimeInterval(d.h * 3600)
            if d.p, pins > 0 { n.pinned = true; pins -= 1 }
            return n
        }
        notes += made
        for s in all.stacks where !extraFolders.contains(s.name) {
            extraFolders.append(s.name)
            if bands[s.name] == nil { bands[s.name] = s.band }
        }
        for s in all.shelves.reversed() {
            let name = addShelf(s.name)
            let free = s.stacks.filter { x in !shelves.contains { $0.stacks.contains(x) } }
            shelve(free, on: name)
        }
        saveStacks(); save()
    }

    /// The example notes go. A stack or a shelf stays when something of the person's own is in it.
    func clearMonths() {
        guard let all = Months.read() else { return }
        notes.removeAll { $0.id.hasPrefix("ex-") }
        steps = []; touched = nil
        for k in history.keys where k.hasPrefix("ex-") { history[k] = nil }
        let empty = Set(all.stacks.map(\.name).filter { s in s != Prefs.home && s != "Inbox" && !notes.contains { $0.folder == s } })
        extraFolders.removeAll { empty.contains($0) }
        for s in empty { bands[s] = nil; made[s] = nil }
        let names = Set(all.shelves.map(\.name))
        for i in shelves.indices { shelves[i].stacks.removeAll { empty.contains($0) } }
        shelves.removeAll { names.contains($0.name) && $0.stacks.isEmpty }
        saveShelves(); saveStacks(); save()
    }
}
