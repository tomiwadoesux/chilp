import Foundation

/// The test set. Written before the app. Each case: the list as it stands,
/// what the person says, and the ops that must come out. `code` cases the
/// router must handle; `model` cases are the real exam.
public struct TestCase: Sendable {
    public enum Via: Sendable { case code, model }
    public let id: String
    public let list: [String]
    public let say: String
    public let expect: [Op]
    public let via: Via
}

public enum TestSet {
    static let g = ["Milk", "Eggs", "Bananas", "Bread", "Butter", "Diet coke", "Peanut butter"]
    static func add(_ names: String...) -> Op { .add(names.map { NewItem(name: $0) }) }

    public static let cases: [TestCase] = [
        TestCase(id: "add-1", list: [], say: "milk, eggs, bananas, bread, butter, diet coke and peanut butter", expect: [add("milk", "eggs", "bananas", "bread", "butter", "diet coke", "peanut butter")], via: .code),
        TestCase(id: "add-2", list: g, say: "let's add coffee and greek yogurt too", expect: [add("coffee", "greek yogurt")], via: .code),
        TestCase(id: "add-3", list: g, say: "add two cartons of milk", expect: [.add([NewItem(name: "milk", qty: "2 cartons")])], via: .code),
        TestCase(id: "add-4", list: g, say: "we need rice", expect: [add("rice")], via: .code),
        TestCase(id: "add-5", list: g, say: "and coffee too", expect: [add("coffee")], via: .code),
        TestCase(id: "add-6", list: g, say: "don't forget garri", expect: [add("garri")], via: .code),
        TestCase(id: "add-7", list: g, say: "put a dozen eggs on the list", expect: [.add([NewItem(name: "eggs", qty: "12")])], via: .code),
        TestCase(id: "add-8", list: g, say: "add milk, no, almond milk", expect: [add("almond milk")], via: .model),
        TestCase(id: "add-9", list: g, say: "get me some plantain and palm oil", expect: [add("plantain", "palm oil")], via: .code),
        TestCase(id: "add-10", list: g, say: "mac and cheese", expect: [add("mac and cheese")], via: .model),

        TestCase(id: "check-1", list: g, say: "and then actually, I think I have bananas and bread already", expect: [.check(["bananas", "bread"])], via: .code),
        TestCase(id: "check-2", list: g, say: "tick bread", expect: [.check(["bread"])], via: .code),
        TestCase(id: "check-3", list: g, say: "done with eggs", expect: [.check(["eggs"])], via: .code),
        TestCase(id: "check-4", list: g, say: "got the milk", expect: [.check(["milk"])], via: .code),
        TestCase(id: "check-5", list: g, say: "check off the first two", expect: [.check(["Milk", "Eggs"])], via: .model),
        TestCase(id: "check-6", list: g, say: "everything except peanut butter is done", expect: [.check(["Milk", "Eggs", "Bananas", "Bread", "Butter", "Diet coke"])], via: .model),
        TestCase(id: "check-7", list: ["Milk", "Greek yogurt"], say: "tick yogurt", expect: [.check(["yogurt"])], via: .code),
        TestCase(id: "check-8", list: g, say: "we've got butter at home", expect: [.check(["butter"])], via: .code),

        TestCase(id: "uncheck-1", list: g, say: "uncheck bread", expect: [.uncheck(["bread"])], via: .code),
        TestCase(id: "undo-1", list: g, say: "no, put it back", expect: [.undo], via: .code),
        TestCase(id: "undo-2", list: g, say: "undo that", expect: [.undo], via: .code),

        TestCase(id: "remove-1", list: g, say: "take bread off", expect: [.remove(["bread"])], via: .code),
        TestCase(id: "remove-2", list: g, say: "remove the diet coke", expect: [.remove(["diet coke"])], via: .code),
        TestCase(id: "remove-3", list: g, say: "we don't need butter anymore", expect: [.remove(["butter"])], via: .code),

        TestCase(id: "edit-1", list: ["Milk", "Yogurt"], say: "the yogurt, make it greek yogurt", expect: [.rename(from: "Yogurt", to: "Greek yogurt")], via: .model),
        TestCase(id: "edit-2", list: g, say: "change milk to oat milk", expect: [.rename(from: "Milk", to: "Oat milk")], via: .model),
        TestCase(id: "edit-3", list: g, say: "move bread to the top", expect: [.move(item: "Bread", to: .top)], via: .model),

        TestCase(id: "group-1", list: g, say: "great, now can you separate these by section of the grocery store", expect: [.regroup(by: .section)], via: .code),
        TestCase(id: "group-2", list: g, say: "sort it by aisle", expect: [.regroup(by: .section)], via: .code),
        TestCase(id: "group-3", list: g, say: "one list again, no sections", expect: [.regroup(by: .flat)], via: .code),

        TestCase(id: "clear-1", list: g, say: "clear the list", expect: [.clear], via: .code),
        TestCase(id: "clear-2", list: g, say: "start over", expect: [.clear], via: .code),

        TestCase(id: "multi-1", list: g, say: "add coffee and tick bread", expect: [add("coffee"), .check(["bread"])], via: .code),
        TestCase(id: "multi-2", list: g, say: "add coffee. then take milk off. then sort by section", expect: [add("coffee"), .remove(["milk"]), .regroup(by: .section)], via: .code),

        TestCase(id: "noop-1", list: g, say: "what is on my list", expect: [.noop(reason: nil)], via: .model),
        TestCase(id: "noop-2", list: g, say: "did I add eggs", expect: [.noop(reason: nil)], via: .model),
        TestCase(id: "noop-3", list: g, say: "set a reminder for 5pm", expect: [.noop(reason: nil)], via: .model),

        TestCase(id: "local-1", list: [], say: "ewedu, ponmo, titus fish and agege bread", expect: [add("ewedu", "ponmo", "titus fish", "agege bread")], via: .code),
        TestCase(id: "local-2", list: ["Garri", "Indomie"], say: "I have garri already", expect: [.check(["garri"])], via: .code),
    ]

    /// Loose comparison: lowercase names, ignore noop reasons.
    public static func same(_ a: [Op], _ b: [Op]) -> Bool {
        func norm(_ op: Op) -> String {
            switch op {
            case .add(let items): return "add:" + items.map { "\($0.name.lowercased())|\($0.qty ?? "")" }.joined(separator: ",")
            case .check(let x): return "check:" + x.map { $0.lowercased() }.joined(separator: ",")
            case .uncheck(let x): return "uncheck:" + x.map { $0.lowercased() }.joined(separator: ",")
            case .remove(let x): return "remove:" + x.map { $0.lowercased() }.joined(separator: ",")
            case .rename(let f, let t, _): return "rename:\(f.lowercased())>\(t.lowercased())"
            case .move(let i, let to): return "move:\(i.lowercased())>\(to.rawValue)"
            case .regroup(let by): return "regroup:\(by.rawValue)"
            case .clear: return "clear"
            case .undo: return "undo"
            case .noop: return "noop"
            }
        }
        return a.map(norm) == b.map(norm)
    }
}
