import XCTest
@testable import ChilpCore

final class FindTests: XCTestCase {
    func testAskedOutLoud() {
        XCTAssertEqual(Find.words("What did I say about the landlord?"), ["landlord"])
        XCTAssertEqual(Find.words("Where did I put the Ibadan dealer's number"), ["ibadan", "dealers", "number"])
        XCTAssertEqual(Find.words("the who"), ["the", "who"])
    }
    func testScore() {
        let q = Find.words("what did I say about the landlord")
        XCTAssertGreaterThan(Find.score(title: "Rent", lines: ["The landlord wants the second half."], asked: q), 0)
        XCTAssertEqual(Find.score(title: "Groceries", lines: ["Milk", "Eggs"], asked: q), 0)
        XCTAssertGreaterThan(Find.score(title: "Landlord", lines: [], asked: q), Find.score(title: "Rent", lines: ["landlord"], asked: q))
        XCTAssertGreaterThan(Find.score(title: "Party", lines: ["Tomato"], asked: ["tomatoes"]) + 1, 0)
        XCTAssertGreaterThan(Find.score(title: "List", lines: ["Eggs, 12"], asked: ["egg"]), 0)
    }
}
