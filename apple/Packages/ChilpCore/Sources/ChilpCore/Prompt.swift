import Foundation

/// What the model is told, and how its answer is turned into typed ops.
public enum Prompt {
    public static let instructions = """
    You edit a shopping list by voice. You never write the list. You output only a plan of operations.
    Ops: add (items: names, quantity in the name is fine), check (items already bought or already owned), uncheck, remove (take off the list), rename (from, to), move (item, to: top or bottom), regroup (by: section or none), clear, undo, noop (reason).
    Rules: use item names exactly as they appear on the list when referring to existing items. "I already have X" means check X. "Take X off" means remove. "Actually, Y" after adding X means fix X to Y. Never invent items the person did not say. If unsure, noop with a reason.
    """

    public static let examples: [(list: String, say: String, answer: String)] = [
        ("(empty)", "milk, eggs, bananas, bread, butter, diet coke and peanut butter",
         #"{"ops":[{"op":"add","items":["milk","eggs","bananas","bread","butter","diet coke","peanut butter"]}]}"#),
        ("1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Bananas\n4. [ ] Bread", "and then actually, I think I have bananas and bread already",
         #"{"ops":[{"op":"check","items":["Bananas","Bread"]}]}"#),
        ("1. [ ] Milk\n2. [ ] Yogurt", "the yogurt, make it greek yogurt",
         #"{"ops":[{"op":"rename","from":"Yogurt","to":"Greek yogurt"}]}"#),
        ("1. [ ] Milk\n2. [ ] Eggs\n3. [ ] Coffee", "can you separate these by section of the grocery store",
         #"{"ops":[{"op":"regroup","by":"section"}]}"#),
        ("1. [ ] Milk", "what time is it",
         #"{"ops":[{"op":"noop","reason":"not a list edit"}]}"#),
    ]

    /// One prompt string: examples, then the live turn.
    public static func build(state: ListState, utterance: String) -> String {
        var s = ""
        for ex in examples {
            s += "LIST:\n\(ex.list)\nSAID: \(ex.say)\nPLAN: \(ex.answer)\n\n"
        }
        s += "LIST:\n\(Ops.listForPrompt(state))\nSAID: \(utterance)\nPLAN:"
        return s
    }

    /// Turn loose JSON (`{"ops":[...]}`) into typed ops. Anything malformed is dropped.
    public static func parse(json text: String) -> [Op] {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else { return [] }
        let slice = String(text[start...end])
        guard let data = slice.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = obj["ops"] as? [[String: Any]] else { return [] }
        return raw.compactMap { o in
            guard let kind = o["op"] as? String else { return nil }
            // For one thing the model often says "item" where it was asked for "items". It is the same answer.
            let items = (o["items"] as? [Any] ?? [o["item"] as Any]).compactMap { $0 as? String }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            switch kind {
            case "add": return items.isEmpty ? nil : .add(items.map { NewItem(name: $0) })
            case "check": return items.isEmpty ? nil : .check(items)
            case "uncheck": return items.isEmpty ? nil : .uncheck(items)
            case "remove": return items.isEmpty ? nil : .remove(items)
            case "rename":
                guard let f = o["from"] as? String, let t = o["to"] as? String else { return nil }
                return .rename(from: f, to: t)
            case "move":
                guard let i = o["item"] as? String else { return nil }
                return .move(item: i, to: (o["to"] as? String) == "bottom" ? .bottom : .top)
            case "regroup": return .regroup(by: (o["by"] as? String) == "none" ? .flat : .section)
            case "clear": return .clear
            case "undo": return .undo
            case "noop": return .noop(reason: o["reason"] as? String)
            default: return nil
            }
        }
    }

    /// GBNF grammar for llama.cpp: forces `{"ops":[...]}` with known op names only.
    public static let gbnf = #"""
    root   ::= "{" ws "\"ops\"" ws ":" ws "[" ws (op (ws "," ws op)*)? ws "]" ws "}"
    op     ::= "{" ws "\"op\"" ws ":" ws kind (ws "," ws field)* ws "}"
    kind   ::= "\"add\"" | "\"check\"" | "\"uncheck\"" | "\"remove\"" | "\"rename\"" | "\"move\"" | "\"regroup\"" | "\"clear\"" | "\"undo\"" | "\"noop\""
    field  ::= "\"items\"" ws ":" ws "[" ws (str (ws "," ws str)*)? ws "]"
             | "\"from\"" ws ":" ws str | "\"to\"" ws ":" ws str | "\"item\"" ws ":" ws str
             | "\"by\"" ws ":" ws ("\"section\"" | "\"none\"") | "\"reason\"" ws ":" ws str
    str    ::= "\"" ([^"\\] | "\\" .)* "\""
    ws     ::= [ \t\n]*
    """#
}
