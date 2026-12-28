import XCTest
@testable import ChilpCore

/// The same cases as format.test.ts and title.test.ts, so both phones do the same thing with the same words.
final class FormatTests: XCTestCase {
    func talk(_ start: String, _ said: String...) -> String {
        said.reduce(start) { b, s in (Format.command(b, s, titles: ["Rain on the roof", "Call notes"]) ?? Format.goOn(b, s)).body }
    }

    func testHeadings() {
        XCTAssertEqual(talk("", "New heading, food"), "# Food")
        XCTAssertEqual(talk("Hello there.", "Smaller heading, drinks", "zobo with no sugar"), "Hello there.\n\n## Drinks\nZobo with no sugar.")
        XCTAssertEqual(talk("", "heading home now"), "Heading home now.")
        XCTAssertEqual(talk("What stayed with me.", "Make that a heading"), "# What stayed with me")
    }
    func testLooks() {
        let b = "Call Mum Tuesday, or Friday maybe. Bring the passport."
        XCTAssertEqual(talk(b, "Make Friday bold"), "Call Mum Tuesday, or **Friday** maybe. Bring the passport.")
        XCTAssertTrue(talk(b, "Italic on maybe.").contains("*maybe*"))
        XCTAssertTrue(talk(b, "Underline passport").contains("the __passport__."))
        XCTAssertTrue(talk(b, "Cross out Tuesday").contains("~~Tuesday~~"))
        XCTAssertEqual(talk(b, "Highlight that part"), "Call Mum Tuesday, or Friday maybe. ==Bring the passport.==")
        XCTAssertEqual(Format.command(b, "underline London"), Format.Change(b, "“london” is not in this note"))
        XCTAssertEqual(talk("", "highlight of my day was the food"), "Highlight of my day was the food.")
    }
    func testQuote() {
        XCTAssertEqual(talk("He said this. Sit still long enough.", "Quote that"), "He said this.\n> Sit still long enough.")
        XCTAssertEqual(talk("Sit still.", "quote that", "I liked it"), "> Sit still.\nI liked it.")
    }
    func testLists() {
        XCTAssertEqual(talk("Speaker, two chairs and ice.", "Make these a checklist"), "[ ] Speaker\n[ ] Two chairs\n[ ] Ice")
        XCTAssertEqual(talk("Everyone picks one song. Food at the slow part.", "Number these", "Play the whole album"), "1. Everyone picks one song\n1. Food at the slow part\n1. Play the whole album")
        XCTAssertEqual(talk("Chin chin. Drinks.", "Make these points", "zobo", "move that in", "water"), "* Chin chin\n* Drinks\n  - Zobo\n  - Water")
        XCTAssertEqual(talk("[ ] Ice\n[ ] Chairs", "tick the chairs"), "[ ] Ice\n[x] Chairs")
    }
    func testTable() {
        let b = "Things he does.\n\ntv off, 2:10, the beat flips\nreincarnated, 0:42, voice goes rough, like an old record"
        let t = talk(b, "Put these in a table. Song, time, what I heard.")
        XCTAssertEqual(t, "Things he does.\n\n| Song | Time | What I heard |\n| tv off | 2:10 | The beat flips |\n| reincarnated | 0:42 | Voice goes rough, like an old record |")
        let more = Format.goOn(t, "Add hey now. One minute eleven. He whispers, then the beat drops.")
        XCTAssertEqual(more.note, "Added hey now")
        XCTAssertEqual(more.body.components(separatedBy: "\n").last, "| hey now | 1:11 | He whispers, then the beat drops |")
        XCTAssertEqual(talk(t, "turn that table back into text"), "Things he does.\n\ntv off, 2:10, The beat flips\nreincarnated, 0:42, Voice goes rough, like an old record")
        XCTAssertNil(more.ask)
        XCTAssertEqual(Format.refine(more.body, columns: [], rows: [["", "1:11", "Hey now"]], replace: 1), more.body)
        let gap = Format.goOn(t, "Hey now at one minute eleven he whispers.")
        XCTAssertEqual(gap.ask?.rows, 1)
        XCTAssertEqual(Format.refine(gap.body, columns: [], rows: [["hey now", "1:11", "he whispers"]], replace: 1)?.components(separatedBy: "\n").last, "| hey now | 1:11 | He whispers |")
        XCTAssertNil(Format.refine(more.body, columns: [], rows: [["hey now", "1:11"]], replace: 1))
    }
    func testFold() {
        let b = "# Food\nRice.\n\n# Old set list\nOne.\n## Part two\nTwo.\n# After\nEnd."
        let f = Format.command(b, "Fold the old set list")
        XCTAssertEqual(f?.note, "Folded Old set list")
        let shown = Format.blocks(f?.body ?? "")
        XCTAssertEqual(shown.count, 6)
        XCTAssertEqual(shown[3].what, .heading(big: true, folded: true, hidden: 3))
        XCTAssertEqual(talk(f?.body ?? "", "unfold old set list"), b)
        XCTAssertNil(Format.command(b, "fold the laundry"))
    }
    func testSpansAndNumbers() {
        XCTAssertEqual(Format.spans("Waiting is **work** you *cannot* see 2 * 3").map(\.text), ["Waiting is ", "work", " you ", "cannot", " see 2 * 3"])
        let s = Format.spans("==**a** b==")
        XCTAssertTrue(s[0].look.bold && s[0].look.high && !s[1].look.bold && s[1].look.high)
        let n = Format.blocks("1. a\n1. b\n\n1. c").compactMap { b -> Int? in if case .item(_, _, let n, _) = b.what { return n }; return nil }
        XCTAssertEqual(n, [1, 2, 1])
        XCTAssertEqual(talk("The rest is in.", "link to rain on the roof"), "The rest is in. [[Rain on the roof]]")
    }
    func testTouchPlainClock() {
        XCTAssertEqual(Format.touch("Hi.\n[ ] Ice", 1), Format.Change("Hi.\n[x] Ice", "Ticked Ice"))
        XCTAssertNil(Format.touch("Hi.", 0))
        XCTAssertEqual(Format.plain("# Food\n* **Rice**\n1. a\n1. b\n> Yes\n| A | B |\n| c | d |"), "Food\n• Rice\n1. a\n2. b\n“Yes”\nA, B\nc, d")
        XCTAssertEqual(["one minute eleven", "2 minutes and forty two seconds", "three minutes", "last minute"].map(Format.clock), ["1:11", "2:42", "3:00", "last minute"])
    }
    func testAddingByName() {
        XCTAssertEqual(Format.addTo("In my TTG notes, add hey now, one minute eleven.").map { [$0.name, $0.text] }, [["TTG notes", "hey now, one minute eleven."]])
        XCTAssertEqual(Format.addTo("add two bags of ice to my party list").map { [$0.name, $0.text] }, [["party list", "two bags of ice"]])
        XCTAssertTrue(Format.addTo("milk and eggs").isEmpty)
        // As it was once heard: "at" for "add", and a full stop for the pause.
        XCTAssertEqual(Format.addTo("In my TTG notes. At hey now, minute eleven.").map { [$0.name, $0.text] }, [["TTG notes", "hey now, minute eleven."]])
        XCTAssertEqual(Format.addTo("In my TTG notes, hey now, one minute eleven.").map { [$0.name, $0.text] }, [["TTG notes", "hey now, one minute eleven."]])
        XCTAssertEqual(Router.route("Oat milk, eggs, tomatoes, and."), Router.route("Oat milk, eggs, tomatoes"))
        XCTAssertEqual(Format.title("TTG", in: ["Call notes", "TTG notes"]), "TTG notes")
        XCTAssertNil(Format.title("list", in: ["Grocery list"]))
    }
    func testTitles() {
        XCTAssertEqual(Titles.clean("\"Rent and the flat.\""), "Rent and the flat")
        XCTAssertEqual(Titles.clean("Title: Things to ask the landlord about the generator"), "Things to ask the landlord")
        XCTAssertEqual(Titles.clean("**Kendrick’s voice in the**"), "Kendrick’s voice")
        XCTAssertEqual(Titles.clean("\n\n"), "")
        XCTAssertEqual(Titles.quick(items: ["Oat milk", "Eggs", "Tomatoes", "Coffee beans"], lines: []), "Groceries")
        XCTAssertEqual(Titles.quick(items: ["Charger", "Passport"], lines: []), "Charger and passport")
        XCTAssertEqual(Titles.quick(items: ["Charger", "Passport", "Two shirts"], lines: []), "Charger and 2 more")
        XCTAssertEqual(Titles.quick(items: [], lines: ["Okay so I need to call the supplier on Monday about the deposit."]), "Call the supplier on Monday")
        XCTAssertEqual(Titles.quick(items: [], lines: ["The part where he drops his voice, right before the beat turns."]), "The part where he drops")
        XCTAssertEqual(Titles.quick(items: [], lines: []), "")
    }
    func testOneThingMayComeAsItem() {
        XCTAssertEqual(Prompt.parse(json: #"{"ops":[{"op":"remove","item":"Milk"}]}"#), [.remove(["Milk"])])
        XCTAssertEqual(Prompt.parse(json: #"{"ops":[{"op":"remove"}]}"#), [])
    }
    func testAboutLooks() {
        for t in ["New heading, food", "Smaller heading, drinks", "Heading: food", "Okay, put these in a table", "Make them points", "Number these"] { XCTAssertTrue(Format.aboutLooks(t), t) }
        for t in ["Milk, eggs and bread", "Heading home, call mum", "Add a table", "Tick the milk", "Make that two", "Number 9 screws"] { XCTAssertFalse(Format.aboutLooks(t), t) }
    }
    func testShelves() {
        XCTAssertEqual(AppCommands.parse("new shelf church"), .newShelf("Church"))
        XCTAssertEqual(AppCommands.parse("put this stack on the work shelf"), .shelve(stack: nil, shelf: "Work"))
        XCTAssertEqual(AppCommands.parse("put poems on the home shelf"), .shelve(stack: "poems", shelf: "Home"))
        XCTAssertEqual(AppCommands.parse("show my shelves"), .shelves)
    }
}
