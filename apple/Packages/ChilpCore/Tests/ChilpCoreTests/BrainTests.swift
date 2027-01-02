import XCTest
@testable import ChilpCore

/// The same cases as brain.test.ts and think.test.ts, and every saved answer done the same way as on Android.
final class BrainTests: XCTestCase {
    func list(_ names: [(String, String?, Bool)]) -> ListState { ListState(title: "", items: names.map { Item(name: $0.0, qty: $0.1, checked: $0.2) }) }
    let table = "Things he does.\n\n| Song | Time | What I heard |\n| tv off | 2:10 | The beat flips |\n| peekaboo | 1:05 | Says it twice |"

    func testWhatItIsShown() {
        let g = Page(title: "Grocery list", stack: "Lists", list: list([("Milk", nil, false), ("Eggs", "12", false), ("Rice", nil, true)]))
        XCTAssertEqual(Brain.describe(.init(screen: "home", open: g, touched: .init(title: "Grocery list", items: ["Eggs"]), said: "add a dozen eggs", stacks: ["Inbox", "Lists"], notes: [g, Page(title: "House", stack: "Inbox", kind: "text")])),
            "SCREEN: note \"Grocery list\" in stack Lists\nOPEN NOTE (list\n1. [ ] Milk\n2. [ ] Eggs (12)\n3. [x] Rice)\nLAST TOUCHED: Eggs in \"Grocery list\"\nLAST SAID: add a dozen eggs\nSTACKS: Inbox, Lists\nNOTES, newest first: Grocery list (list, Lists); House (text, Inbox)")
        let t = Page(title: "TTG notes", stack: "Music", kind: "text", body: table, pinned: true)
        XCTAssertEqual(Brain.describe(.init(screen: "home", open: t, touched: .init(title: "TTG notes", row: true), stacks: ["Music"], notes: [])),
            "SCREEN: note \"TTG notes\" in stack Music, pinned\nOPEN NOTE (table, columns Song / Time / What I heard\n1. tv off | 2:10 | The beat flips\n2. peekaboo | 1:05 | Says it twice)\nLAST TOUCHED: the last row of \"TTG notes\"\nSTACKS: Music\nNOTES, newest first: ")
        XCTAssertEqual(Brain.describe(.init(screen: "home", open: Page(title: "House", stack: "Inbox", kind: "text", body: "# Rent\nIt goes up in **May**."), stacks: ["Music"], notes: [])),
            "SCREEN: note \"House\" in stack Inbox\nOPEN NOTE (text\nRent\nIt goes up in May.)\nLAST TOUCHED: nothing yet\nSTACKS: Music\nNOTES, newest first: ")
        XCTAssertEqual(Brain.describe(.init(screen: "search", found: ["House"], stacks: ["Music"], notes: [])), "SCREEN: search\nLAST TOUCHED: nothing yet\nFOUND: House\nSTACKS: Music\nNOTES, newest first: ")
        let long = Brain.describe(.init(screen: "home", open: Page(title: "a", stack: "b", kind: "text", body: String(repeating: "word ", count: 2000) + "the end"), stacks: [], notes: []))
        XCTAssertTrue(long.count < 1700 && long.contains("the end)"))
        XCTAssertEqual([Brain.kind("text", table), Brain.kind("text", table + "\nAnd more."), Brain.kind("poem", "a")], ["table", "text", "poem"])
    }

    func parse(_ s: String) -> [Act] { Brain.parse(Data(s.utf8)) }
    func testAnswersAreReadStrictly() {
        XCTAssertEqual(parse(#"{"actions":[{"do":"tick","item":"Milk"},{"do":"add","items":["eggs",3,null," "]},"no",{"nope":1},{"do":"new_note","title":"<UNKNOWN>","kind":"list","on":"yes"}]}"#),
                       [Act("tick") { $0.item = "Milk"; $0.items = ["Milk"] }, Act("add") { $0.items = ["eggs", "3"] }, Act("new_note") { $0.kind = "list" }])
        XCTAssertEqual(parse("x"), [])
        XCTAssertEqual(parse("[" + Array(repeating: #"{"do":"pin","on":false}"#, count: 40).joined(separator: ",") + "]").count, 12)
        XCTAssertEqual(parse(#"[{"do":"pin","on":false}]"#)[0].on, false)
    }
    func testOwnWords() {
        XCTAssertEqual(Brain.ownWords("so, the light comes in from the side around five", "The light comes in from the side around five."), "so, the light comes in from the side around five")
        XCTAssertEqual(Brain.ownWords("meet at five, no, sorry, meet at six", "meet at six"), "meet at six")
    }
    func testLongTalkIsNeverSent() {
        let long = "he shouted go back and nobody in the whole wide street moved even a little bit"
        XCTAssertFalse(Brain.needed(long, open: "text"))
        XCTAssertTrue(Brain.needed(long, open: nil))
        XCTAssertTrue(Brain.needed("okay now move the part about the rent to the end of the note please and thank you", open: "text"))
        XCTAssertFalse(Brain.needed(String(repeating: "word ", count: 80), open: nil))
        XCTAssertFalse(Brain.needed("  ", open: nil))
    }
    func testPlainOrders() {
        XCTAssertEqual(["Go home.", "back", "Okay, take that back", "undo it please", "undo me slowly", "go back to the shop"].map(Brain.plainOrder), [.home, .back, .undo, .undo, nil, nil])
    }
    func testCounting() {
        func c(_ s: String) -> [String]? { Brain.counted(s, ["Milk", "Eggs", "Bread", "Garri", "Rice"]).map { [$0.does] + ($0.items ?? []) } }
        XCTAssertEqual(c("remove the last two"), ["remove", "Garri", "Rice"])
        XCTAssertEqual(c("Tick the first three items."), ["tick", "Milk", "Eggs", "Bread"])
        XCTAssertEqual(c("delete the first item on the list"), ["remove", "Milk"])
        XCTAssertEqual(c("remove item three"), ["remove", "Bread"])
        XCTAssertEqual(c("untick the second one"), ["untick", "Eggs"])
        XCTAssertEqual(c("cross off number 4"), ["tick", "Garri"])
        XCTAssertEqual(c("delete last item listed"), ["remove", "Rice"])
        for s in ["remove the last nine", "remove item twelve", "remove the milk", "the last two", "remove the last supper painting"] { XCTAssertNil(c(s), s) }
    }
    func testGivenName() {
        XCTAssertEqual(["Call this rent.", "rename it to slow start", "okay, name this note Album night", "call it printer meeting please", "call it a day", "call this number tomorrow", "call this whole thing off before anybody in the house notices", "call Mum", "name it and claim it", "Call this node slow start"].map(Brain.givenName),
                       ["rent", "slow start", "Album night", "printer meeting", nil, nil, nil, nil, nil, "slow start"])
    }
    func testRows() {
        XCTAssertEqual(Format.addRow(table + "\n\nLater.", ["hey now", "1:11", "The pause", "before the verse"]), table + "\n| hey now | 1:11 | The pause, before the verse |\n\nLater.")
        XCTAssertNil(Format.addRow("only words", ["a"]))
        XCTAssertEqual(Format.dropRow(table, "1")?.body, table.replacingOccurrences(of: "\n| tv off | 2:10 | The beat flips |", with: ""))
        XCTAssertEqual(Format.dropRow(table, "last")?.row, "peekaboo")
        XCTAssertNil(Format.dropRow(table, "3"))
        XCTAssertEqual(Format.newTable(["team", "score"], [["Home", "2", "late"], ["Away", ""]]), "| Team | Score |\n| Home | 2, late |\n| Away | · |")
        XCTAssertTrue(Format.fills(table, "hey now. One minute eleven. The pause."))
        XCTAssertFalse(Format.fills(table, "that on Euphoria he switches the flow"))
    }
    func testWithoutLast() {
        XCTAssertEqual(Format.withoutLast("One. Two. Three.", poem: false), "One. Two.")
        XCTAssertEqual(Format.withoutLast("a\nb", poem: true), "a")
        XCTAssertEqual(Format.withoutLast("Words. More.\n| a | b |", poem: false), "Words. More.")
    }

    /// Every saved answer ends the same way on both phones.
    func testSameAsAndroid() throws {
        struct File: Decodable {
            struct P: Decodable, Equatable { var id, title, stack, kind, body: String; var pinned, sorted: Bool; var items: [Row] }
            struct Row: Decodable, Equatable {
                var name, qty: String, done: Bool
                init(_ i: Item) { name = i.name; qty = i.qty ?? ""; done = i.checked }
                init(from d: Decoder) throws { var c = try d.unkeyedContainer(); name = try c.decode(String.self); qty = try c.decode(String.self); done = try c.decode(Bool.self) }
            }
            struct Out: Decodable { var ok: Bool, note, ask: String, changed: Bool }
            struct Turn: Decodable { var said: String, path, after: [String], out: Out?, pages: [P], gone: [String], stacks: [String]? }
            var stacks: [String], pages: [P], turns: [Turn]
        }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("answers.json")
        let data = try Data(contentsOf: url), file = try JSONDecoder().decode(File.self, from: data)
        let raw = (try JSONSerialization.jsonObject(with: data) as! [String: Any])["turns"] as! [[String: Any]]
        let pages = file.pages.map { p in Page(id: p.id, title: p.title, stack: p.stack, kind: p.kind, body: p.body, list: ListState(title: p.title, items: p.items.map { Item(name: $0.name, qty: $0.qty.isEmpty ? nil : $0.qty, checked: $0.done) }, grouped: p.sorted), pinned: p.pinned, mine: true) }
        func place(_ s: String) -> Place {
            let i = s.firstIndex(of: ":").map { String(s[s.index(after: $0)...]) } ?? ""
            return s.hasPrefix("note:") ? .note(i) : s.hasPrefix("folder:") ? .stack(i) : s == "folders" ? .stacks : s == "recent" ? .recent : .search
        }
        var bad: [String] = []
        for (t, r) in zip(file.turns, raw) {
            var b = Book(pages: pages, stacks: file.stacks, path: t.path.map(place)); b.home = "Inbox"
            let acts = Brain.parse(try JSONSerialization.data(withJSONObject: r["acts"]!))
            let out = b.settle(acts, said: t.said)
            func fail(_ what: String) { bad.append("\(t.said) [\(what)]") }
            guard (out == nil) == (t.out == nil) else { fail("answered or not"); continue }
            if let out, let o = t.out, out.ok != o.ok || out.note != o.note || (out.ask ?? "") != o.ask || out.changed != o.changed { fail("\(out.ok) \(out.note) \(out.ask ?? "") \(out.changed), not \(o)") }
            let known = Set(pages.map(\.id))
            func name(_ id: String) -> String { known.contains(id) ? id : "new" }
            let now = b.pages.map { p in (id: name(p.id), title: p.title, stack: p.stack, kind: p.kind, body: p.body, pinned: p.pinned, sorted: p.list.grouped, items: p.list.items.map(File.Row.init)) }
            for p in t.pages where !now.contains(where: { $0.id == p.id && $0.title == p.title && $0.stack == p.stack && $0.kind == p.kind && $0.body == p.body && $0.pinned == p.pinned && $0.sorted == p.sorted && $0.items == p.items }) { fail("page \(p), not \(now.filter { $0.id == p.id })") }
            if b.pages.count != pages.count - t.gone.count + t.pages.filter({ $0.id == "new" }).count { fail("number of pages") }
            if zip(pages, pages.map { p in b.pages.first { $0.id == p.id } }).contains(where: { a, c in a != c && !t.pages.contains { $0.id == a.id } && !t.gone.contains(a.id) }) { fail("changed something else") }
            if b.path.map({ p -> Place in if case .note(let id) = p { return .note(name(id)) }; return p }) != t.after.map(place) { fail("path \(b.path), not \(t.after)") }
            if b.stacks.sorted() != (t.stacks ?? file.stacks).sorted() { fail("stacks \(b.stacks)") }
        }
        XCTAssertGreaterThan(file.turns.count, 200)
        XCTAssertTrue(bad.isEmpty, "\(bad.count) of \(file.turns.count):\n" + bad.prefix(20).joined(separator: "\n"))
    }
}
