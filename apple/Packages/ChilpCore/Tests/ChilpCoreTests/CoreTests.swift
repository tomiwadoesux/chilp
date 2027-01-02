import XCTest
@testable import ChilpCore

final class CoreTests: XCTestCase {
    func list(_ names: [String]) -> ListState {
        Ops.apply([.add(names.map { NewItem(name: $0) })], to: ListState()).state
    }

    func testRouterHandlesEveryCodeCase() {
        for c in TestSet.cases where c.via == .code {
            let ops = Router.route(c.say)
            XCTAssertNotNil(ops, "\(c.id): router returned nil for \"\(c.say)\"")
            if let ops { XCTAssertTrue(TestSet.same(ops, c.expect), "\(c.id): got \(ops) expected \(c.expect)") }
        }
    }

    func testRouterNeverGuessesModelCases() {
        for c in TestSet.cases where c.via == .model {
            if let ops = Router.route(c.say) {
                XCTAssertTrue(TestSet.same(ops, c.expect), "\(c.id): router guessed wrong: \(ops)")
            }
        }
    }

    func testEveryExpectationAppliesCleanly() {
        for c in TestSet.cases {
            let r = Ops.apply(c.expect, to: list(c.list))
            let nonTrivial = c.expect.filter { $0.kind != "undo" && $0.kind != "noop" }.count
            let appliedNonTrivial = r.applied.filter { $0.kind != "undo" && $0.kind != "noop" }.count
            XCTAssertEqual(appliedNonTrivial, nonTrivial, "\(c.id): \(r.rejected)")
        }
    }

    func testAddCheckRegroupKeepsEveryItem() {
        var s = list(["Milk", "Eggs", "Bananas", "Bread", "Butter", "Diet coke", "Peanut butter"])
        s = Ops.apply([.add([NewItem(name: "Coffee"), NewItem(name: "Greek yogurt")])], to: s).state
        s = Ops.apply([.check(["bananas", "bread"])], to: s).state
        let before = s.items.count
        s = Ops.apply([.regroup(by: .section)], to: s).state
        XCTAssertEqual(s.items.count, before)
        XCTAssertEqual(s.items.filter { $0.checked }.map { $0.name }.sorted(), ["Bananas", "Bread"])
        XCTAssertEqual(s.items.first { $0.name == "Milk" }?.section, "Dairy & eggs")
        XCTAssertEqual(s.items.first { $0.name == "Coffee" }?.section, "Beverages")
        XCTAssertEqual(s.items.first { $0.name == "Peanut butter" }?.section, "Pantry")
        XCTAssertTrue(s.grouped)
    }

    func testDuplicatesAreNotAddedTwice() {
        let r = Ops.apply([.add([NewItem(name: "milk")])], to: list(["Milk"]))
        XCTAssertEqual(r.state.items.count, 1)
    }

    func testUnknownItemIsRejected() {
        let r = Ops.apply([.check(["caviar"])], to: list(["Milk"]))
        XCTAssertTrue(r.applied.isEmpty)
        XCTAssertTrue(r.rejected.first?.reason.contains("not on the list") ?? false)
    }

    func testAmbiguousItemIsRejected() {
        let r = Ops.apply([.check(["milk"])], to: list(["Oat milk", "Almond milk"]))
        XCTAssertTrue(r.applied.isEmpty)
        XCTAssertTrue(r.rejected.first?.reason.contains("could be") ?? false)
    }

    func testUndoRestores() {
        let r1 = Ops.apply([.remove(["milk"])], to: list(["Milk"]))
        XCTAssertEqual(r1.state.items.count, 0)
        let r2 = Ops.apply([.undo], to: r1.state, history: r1.history)
        XCTAssertEqual(r2.state.items.map { $0.name }, ["Milk"])
    }

    func testPromptListing() {
        XCTAssertEqual(Ops.listForPrompt(list(["Milk", "Eggs"])), "1. [ ] Milk\n2. [ ] Eggs")
    }

    func testFuzzy() {
        XCTAssertGreaterThan(Fuzzy.similarity("yogurt", "Greek yogurt"), 0.6)
        XCTAssertEqual(Fuzzy.similarity("banana", "Bananas"), 1)
        XCTAssertEqual(Fuzzy.resolveItem("yogurt", in: list(["Milk", "Greek yogurt"]).items).item?.name, "Greek yogurt")
    }

    func testSections() {
        let cases: [(String, String)] = [("Milk", "Dairy & eggs"), ("Diet coke", "Beverages"), ("Bananas", "Produce"), ("Agege bread", "Bakery"), ("Garri", "Pantry"), ("Titus fish", "Meat & fish"), ("Omo detergent", "Household"), ("Ewedu", "Produce"), ("Frozen chicken", "Frozen"), ("Laptop charger", "Other")]
        for (name, section) in cases { XCTAssertEqual(Sections.sectionFor(name), section, name) }
    }

    func testParseModelOutput() {
        let ops = Prompt.parse(json: #"{"ops":[{"op":"check","items":["Bananas","Bread"]},{"op":"fly"},{"op":"add","items":[]}]}"#)
        XCTAssertEqual(ops, [.check(["Bananas", "Bread"])])
        XCTAssertEqual(Prompt.parse(json: #"Sure! {"ops":[{"op":"undo"}]} done"#), [.undo])
    }

    func testAppCommands() {
        XCTAssertEqual(AppCommands.parse("open the grocery list"), .open("grocery"))
        XCTAssertEqual(AppCommands.parse("Open Lists."), .open("lists"))
        XCTAssertEqual(AppCommands.parse("go home"), .home)
        XCTAssertEqual(AppCommands.parse("go back"), .back)
        XCTAssertEqual(AppCommands.parse("show me recent"), .recent)
        XCTAssertEqual(AppCommands.parse("open a new note"), .newNote(kind: "text", title: nil, folder: nil))
        XCTAssertEqual(AppCommands.parse("open a new list"), .newList(title: nil, folder: nil))
        XCTAssertEqual(AppCommands.parse("new folder recipes"), .newFolder("Recipes"))
        XCTAssertEqual(AppCommands.parse("new stack recipes"), .newFolder("Recipes"))
        XCTAssertEqual(AppCommands.parse("make a stack called work stuff"), .newFolder("Work stuff"))
        XCTAssertEqual(AppCommands.parse("add a stack called church"), .newFolder("Church"))
        XCTAssertNil(AppCommands.parse("add a stack of plates"))
        XCTAssertEqual(AppCommands.parse("open the journal folder"), .open("journal"))
        XCTAssertEqual(AppCommands.parse("open the journal stack"), .open("journal"))
        XCTAssertEqual(AppCommands.parse("put this note in the journal stack"), .move("Journal"))
        XCTAssertEqual(AppCommands.parse("create a folder called work stuff"), .newFolder("Work stuff"))
        XCTAssertEqual(AppCommands.parse("new list"), .newList(title: nil, folder: nil))
        XCTAssertEqual(AppCommands.parse("new note"), .newNote(kind: "text", title: nil, folder: nil))
        XCTAssertEqual(AppCommands.parse("new poem called the walk home in poems"), .newNote(kind: "poem", title: "The walk home", folder: "Poems"))
        XCTAssertEqual(AppCommands.parse("new list called packing"), .newList(title: "Packing", folder: nil))
        XCTAssertEqual(AppCommands.parse("start a new list for the party in lists"), .newList(title: "The party", folder: "Lists"))
        XCTAssertEqual(AppCommands.parse("pin this"), .pin)
        XCTAssertEqual(AppCommands.parse("unpin this note"), .unpin)
        XCTAssertEqual(AppCommands.parse("move this to lists"), .move("Lists"))
        XCTAssertEqual(AppCommands.parse("put this note in the journal folder"), .move("Journal"))
        XCTAssertNil(AppCommands.parse("move it to the top"))
        XCTAssertEqual(AppCommands.parse("where did I say something about the landlord"), .search("landlord"))
        XCTAssertEqual(AppCommands.parse("find plantain"), .search("plantain"))
        XCTAssertEqual(AppCommands.parse("rename this to weekend shop"), .renameNote("Weekend shop"))
        XCTAssertNil(AppCommands.parse("milk, eggs and bread"))
        XCTAssertNil(AppCommands.parse("tick the milk"))
        XCTAssertNil(AppCommands.parse("delete that"))
        XCTAssertEqual(AppCommands.resolve("grocery", in: ["Dinner for six", "Grocery list"]), "Grocery list")
        XCTAssertEqual(AppCommands.resolve("lists", in: ["Inbox", "Lists"]), "Lists")
        XCTAssertNil(AppCommands.resolve("taxes", in: ["Inbox", "Lists"]))
    }
}

final class LeavingTests: XCTestCase {
    func testLoneWordsOnly() {
        XCTAssertEqual(Leaving.word(in: "Stop."), "stop")
        XCTAssertEqual(Leaving.word(in: " that’s all "), "that's all")
        XCTAssertEqual(Leaving.word(in: "Bye!"), "bye")
        XCTAssertNil(Leaving.word(in: "stop the car"))
        XCTAssertNil(Leaving.word(in: "I am done with this"))
        XCTAssertNil(Leaving.word(in: ""))
        XCTAssertTrue(Leaving.isYes("Yes."))
        XCTAssertFalse(Leaving.isYes("yesterday's list"))
    }
}
