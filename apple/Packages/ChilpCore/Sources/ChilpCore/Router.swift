import Foundation

/// Deterministic router. Handles the everyday phrasings in code, in well under a
/// millisecond, and returns nil for anything it is not sure about so the model
/// can take over. The model is the fallback, not the engine.
public enum Router {
    // MARK: regex helpers

    private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    static func re(_ pattern: String) -> NSRegularExpression {
        lock.lock(); defer { lock.unlock() }
        if let r = cache[pattern] { return r }
        let r = try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        cache[pattern] = r
        return r
    }

    /// Capture groups of the first match (group 0 = whole), or nil.
    static func match(_ pattern: String, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = re(pattern).firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }

    static func test(_ pattern: String, _ s: String) -> Bool { match(pattern, s) != nil }

    static func replace(_ pattern: String, in s: String, with template: String) -> String {
        re(pattern).stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: template)
    }

    // MARK: vocabulary

    static let numberWords: [(String, String)] = [
        ("half a dozen", "6"), ("a dozen", "12"), ("a couple of", "2"), ("a couple", "2"), ("a few", "3"),
        ("one", "1"), ("two", "2"), ("three", "3"), ("four", "4"), ("five", "5"), ("six", "6"), ("seven", "7"), ("eight", "8"), ("nine", "9"), ("ten", "10"),
    ]
    static let units = "(?:cartons?|bottles?|packs?|packets?|bags?|boxes?|tins?|cans?|loaves?|loaf|dozen|kg|kilos?|litres?|liters?|pieces?|bunch(?:es)?|cups?|sachets?|crates?|tubers?|heads?|jars?|gallons?|pints?|dozens?)"
    static let compounds = ["mac and cheese", "fish and chips", "rice and beans", "beans and rice", "salt and pepper", "bread and butter", "rice and stew", "peanut butter and jelly", "gin and tonic", "cream and sugar", "oil and vinegar", "macaroni and cheese"]

    static let stripTail = "\\s+(?:to|on|onto|in)\\s+(?:the\\s+|my\\s+|our\\s+)?(?:list|grocery list|shopping list)\\s*$"
    static let stripLead = "^(?:xchilp|x chilp|ex chilp|hey xchilp|ok xchilp|okay xchilp|chilp|chup|chop|hey chilp|ok chilp|okay chilp|please|can you|could you|let's|lets|also|and|then|now|oh|um|uh|so|yeah|okay|ok|actually|i think|great|perfect|alright|right|well|hmm)[,\\s]+|^(?:no|nah|nope|wait)[,]\\s+"
    static let handsOff = "\\b(open|find|search|where|what|which|when|read|show|merge|move|rename|change|swap|replace|instead|make it|note|remind|reminder|folder|title|call it|new list|how many|is there|do i have|did i)\\b"
    static let correction = "\\b(no|nope|actually|i mean|not|instead|rather|wait|except|but|without|never)\\b"
    static let vague = "\\b(first|second|third|last|top|bottom|everything|all|rest|both|those|these|that one|this one|\\d+(?:st|nd|rd|th)|half|most)\\b|^(?:it|them|that)$"
    static let cmd = "(?:add|put|get|buy|grab|tick|check|mark|cross|remove|delete|take|drop|uncheck|untick|sort|separate|group|organi[sz]e|split|clear|undo|unsort|untick|bring|scratch|rename|change|move|i have|i already|we have|done)"

    // MARK: pieces

    static func splitItems(_ s: String) -> [String] {
        var t = s
        for c in compounds {
            let pat = c.replacingOccurrences(of: " and ", with: "\\s+and\\s+")
            t = replace(pat, in: t, with: c.replacingOccurrences(of: " and ", with: "\u{1}"))
        }
        t = replace("\\s+(and|plus|&)\\s+", in: t, with: ", ")
        t = replace("\\s+too$", in: t, with: "")
        t = replace("\\s+as well$", in: t, with: "")
        return t.components(separatedBy: ",").map { piece -> String in
            var x = piece.replacingOccurrences(of: "\u{1}", with: " and ").trimmingCharacters(in: .whitespaces)
            x = replace("^(?:some|the)\\s+", in: x, with: "")
            x = replace("^(?:a|an)\\s+(?!dozen|couple|few)", in: x, with: "")
            return x
        }.filter { !$0.isEmpty && !test("^(also|too|as well)$", $0) }
    }

    public static func parseItem(_ raw: String) -> NewItem {
        var s = raw.trimmingCharacters(in: .whitespaces)
        for (w, n) in numberWords where test("^" + NSRegularExpression.escapedPattern(for: w) + "\\s+", s) {
            s = replace("^" + NSRegularExpression.escapedPattern(for: w) + "\\s+", in: s, with: n + " ")
            break
        }
        s = replace("^dozen\\s+", in: s, with: "12 ")
        if let m = match("^(\\d+)\\s+(" + units + ")?\\s*(?:of\\s+)?(.+)$", s) {
            let qty = m[2].isEmpty ? m[1] : "\(m[1]) \(m[2])"
            return NewItem(name: m[3].trimmingCharacters(in: .whitespaces), qty: qty)
        }
        return NewItem(name: s)
    }

    static func stripLeading(_ s: String) -> String {
        var cur = s, prev = ""
        while prev != cur { prev = cur; cur = replace(stripLead, in: cur, with: "") }
        return cur.trimmingCharacters(in: .whitespaces)
    }

    static func concrete(_ items: [String]) -> Bool {
        !items.isEmpty && items.allSatisfy { !test(vague, $0) }
    }

    /// Things that are never a shopping item: fillers, commands said alone, half sentences.
    static let notAnItem = "^(?:um+|uh+|er+|hmm+|so|yes|yeah|yep|no|nope|ok|okay|hello|hi|hey|what|huh|wait|done|and|then|or|a|an|the|it|that|this|them|i|i have|i dont know|i don'?t know|xchilp|x chilp|ex chilp|chilp|chup|chop|add|put|get|buy|tick|check|remove|delete|take|take off|sort|sort it|sort by|clear|undo|move|rename|uncheck|nothing|everything|something|anything)$"
    static func sane(_ items: [NewItem]) -> Bool {
        !items.isEmpty && items.allSatisfy { i in
            let n = i.name.trimmingCharacters(in: .whitespaces)
            if n.isEmpty || n.count > 60 || test(notAnItem, n) { return false }
            if test("^[\\d\\s.-]+$", n) || n.hasPrefix("-") { return false }
            if test("\\b(?:and|then|or)$", n) { return false }
            if test("^(?:take|undo|clear|sort|tick|remove|delete|check)\\b", n) { return false }
            let w = n.lowercased().split(separator: " ")
            if w.count > 1 && Set(w).count == 1 { return false }
            return true
        }
    }

    static func parseClause(_ raw: String, _ ctx: Pointers = Pointers()) -> Op? {
        var s = stripLeading(replace("[.!?]+$", in: raw.trimmingCharacters(in: .whitespaces), with: ""))
        s = replace(stripTail, in: s, with: "").trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        let lower = s.lowercased()

        // take the last thing back: "delete that", "bring it back", "scratch that"
        if test("^(undo|undo (that|this|it)|(put|bring|take) (it|that|this) back|(delete|remove|erase) (that|this|it)( one)?|scratch (that|this)|restore (it|that|this)|never ?mind|cancel( that)?|oops|that'?s wrong|not that( one)?)$", lower) { return .undo }
        // "tick this", "that one is done": the newest open item
        if test("^(?:tick|check|mark|cross)(?: off)? (?:this|that|it)(?: one)?(?: off| done| as done)?$|^(?:this|that)(?: one)? is done$|^done with (?:this|that|it)$", lower) {
            if let last = ctx.last { return .check([last]) }
            return nil
        }
        if test("^(?:untick|uncheck|unmark|un-tick) (?:this|that|it)(?: one)?$", lower) {
            if let last = ctx.lastChecked { return .uncheck([last]) }
            return nil
        }
        // "sort it", "sort the list", and back again
        if test("^(?:sort|organi[sz]e|group|arrange|tidy)(?: (?:it|this|that|them|these|(?:the|this|my) list))?(?: out| up)?$", lower) { return .regroup(by: .section) }
        if test("^(?:unsort|unsort (?:it|this|that)|(?:put (?:it|them) )?back in (?:the )?(?:original |spoken )?order|original order)$", lower) { return .regroup(by: .flat) }
        if test("^(clear|empty|wipe|reset)( the| my)?( whole)?( list)?$|^start (over|again|fresh)$|^delete everything$", lower) { return .clear }
        if test("(separate|group|sort|organi[sz]e|split|arrange|break)\\b.*\\b(section|aisle|isle|categor(y|ies)|store|shop|department)", lower) { return .regroup(by: .section) }
        if test("^(ungroup|flatten|no (more )?(groups|sections)|remove (the )?(groups|sections)|one list)", lower) { return .regroup(by: .flat) }

        if let m = match("^(?:uncheck|untick|un-tick|unmark)\\s+(.+)$", lower) { let it = splitItems(m[1]); return concrete(it) ? .uncheck(it) : nil }
        if let m = match("^put\\s+(.+?)\\s+back(?: on)?$", lower) { let it = splitItems(m[1]); return concrete(it) ? .uncheck(it) : nil }

        if let m = match("^(?:remove|delete|drop|scratch|cross out|take off|forget)\\s+(.+)$", lower) { let it = splitItems(m[1]); return concrete(it) ? .remove(it) : nil }
        if let m = match("^take\\s+(.+?)\\s+off(?: the list| it)?$", lower) { let it = splitItems(m[1]); return concrete(it) ? .remove(it) : nil }
        if let m = match("^(?:i|we) (?:don'?t|do not) need\\s+(.+?)(?: any ?more| after all)?$", lower) { let it = splitItems(m[1]); return concrete(it) ? .remove(it) : nil }

        if let m = match("^(?:tick|check|check off|tick off|mark|mark off|cross off|done with|done|got|bought|grabbed|picked up|found|have got|got the)\\s+(?:off\\s+)?(.+)$", lower) {
            var rest = replace("^(?:the|off the|off)\\s+", in: m[1], with: "")
            rest = replace("\\s+(?:done|off|already|as done)$", in: rest, with: "")
            let it = splitItems(rest); return concrete(it) ? .check(it) : nil
        }
        if let m = match("^(?:actually\\s+|i think\\s+|oh\\s+)*(?:i|we)(?:'ve| have|'ve got| already have| got| have already got)\\s+(?:already\\s+)?(?:got\\s+)?(.+?)(?:\\s+already|\\s+at home|\\s+in the (?:house|fridge))?$", lower) {
            let it = splitItems(m[1]); return concrete(it) ? .check(it) : nil
        }
        if let m = match("^(.+?)\\s+(?:is|are)\\s+(?:done|bought|in the (?:cart|trolley|basket))$", lower) { let it = splitItems(m[1]); return concrete(it) ? .check(it) : nil }

        if let m = match("^(?:add|put|get|buy|grab|pick up|include|i need|we need|need|i want|we want|let me get|don'?t forget|remember)\\s+(.+)$", lower) {
            var rest = replace("^(?:me|us)\\s+", in: m[1], with: "")
            rest = replace("^(?:some|the)\\s+", in: rest, with: "")
            rest = replace("^(?:a|an)\\s+(?!dozen|couple|few)", in: rest, with: "")
            if test(handsOff, rest) || test(correction, rest) { return nil }
            let added = splitItems(rest).map(parseItem)
            return sane(added) ? .add(added) : nil
        }

        if test(handsOff, lower) || test(correction, lower) { return nil }
        let items = splitItems(s)
        if items.isEmpty || items.contains(where: { $0.split(separator: " ").count > 5 }) { return nil }
        let bare = items.map(parseItem)
        return sane(bare) ? .add(bare) : nil
    }

    /// Split an utterance into clauses the router can take one at a time.
    public static func splitClauses(_ text: String) -> [String] {
        let t = stripLeading(replace("\\s+", in: text.trimmingCharacters(in: .whitespaces), with: " "))
        let pattern = "(?:[.;!?]\\s+|,?\\s+(?:and\\s+)?then\\s+|,?\\s+and\\s+(?=\(cmd)\\b)|,\\s+(?=\(cmd)\\b))"
        let ns = t as NSString
        var out: [String] = []
        var last = 0
        for m in re(pattern).matches(in: t, range: NSRange(location: 0, length: ns.length)) {
            out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = m.range.location + m.range.length
        }
        out.append(ns.substring(from: last))
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Ops for the whole utterance, or nil if any clause is unclear.
    public static func route(_ text: String, pointers ctx: Pointers = Pointers()) -> [Op]? {
        // Cut off in the middle: "oat milk, eggs, tomatoes, and."
        let clauses = splitClauses(replace(",?\\s+(?:and|or|um+|uh+)[\\s.,…]*$", in: text, with: ""))
        if clauses.isEmpty { return nil }
        var ops: [Op] = []
        for c in clauses {
            guard let op = parseClause(c, ctx) else { return nil }
            ops.append(op)
        }
        return ops
    }
}

/// What "this", "that" and "it" point at: the newest item still open, and the newest ticked one.
public struct Pointers: Sendable {
    public var last: String?
    public var lastChecked: String?
    public init(last: String? = nil, lastChecked: String? = nil) { self.last = last; self.lastChecked = lastChecked }
    public init(_ items: [Item]) {
        let open = items.filter { !$0.checked }
        last = (open.last ?? items.last)?.name
        lastChecked = items.last(where: { $0.checked })?.name
    }
}
