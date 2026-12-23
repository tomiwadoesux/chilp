import Foundation

public enum Fuzzy {
    static let stop: Set<String> = ["a", "an", "the", "some", "of", "my", "our"]

    public static func normalize(_ s: String) -> String {
        let lowered = s.lowercased()
        var out = ""
        for ch in lowered {
            if ch.isLetter || ch.isNumber || ch == " " { out.append(ch) } else { out.append(" ") }
        }
        let words = out.split(separator: " ").map(String.init).filter { !stop.contains($0) }
        return words.joined(separator: " ")
    }

    static func singular(_ w: String) -> String {
        if w.count > 4, w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.count > 3, w.hasSuffix("es"), !w.hasSuffix("ses") { return String(w.dropLast(2)) }
        if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss") { return String(w.dropLast(1)) }
        return w
    }

    public static func tokens(_ s: String) -> [String] {
        normalize(s).split(separator: " ").map { singular(String($0)) }
    }

    static func levenshtein(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var d = Array(0...b.count)
        for i in 1...a.count {
            var prev = d[0]
            d[0] = i
            for j in 1...b.count {
                let tmp = d[j]
                d[j] = min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = tmp
            }
        }
        return d[b.count]
    }

    /// Consonant skeleton: how a word survives a speech model mishearing it ("gary" ~ "garri").
    static func skeleton(_ w: String) -> String {
        guard let first = w.first else { return "" }
        var out = String(first)
        for ch in w.dropFirst() where !"aeiouy".contains(ch) && out.last != ch { out.append(ch) }
        return out
    }
    static func soundsLike(_ t: String, _ u: String) -> Bool {
        if t.count < 4 || u.count < 4 || t.first != u.first || abs(t.count - u.count) > 2 { return false }
        let a = skeleton(t), b = skeleton(u)
        return a.count >= 2 && a == b
    }

    /// 0...1 similarity between a spoken phrase and an item name.
    public static func similarity(_ spoken: String, _ name: String) -> Double {
        let a = tokens(spoken), b = tokens(name)
        if a.isEmpty || b.isEmpty { return 0 }
        if a.joined(separator: " ") == b.joined(separator: " ") { return 1 }
        var hits = 0
        for t in a where b.contains(where: { u in u == t || (t.count > 3 && u.count > 3 && levenshtein(t, u) <= 1) || soundsLike(t, u) }) {
            hits += 1
        }
        if hits == 0 { return 0 }
        let p = Double(hits) / Double(a.count), r = Double(hits) / Double(b.count)
        return 2 * p * r / (p + r)
    }

    public struct Match { public let item: Item; public let score: Double }

    public static func matchItem(_ spoken: String, in items: [Item], threshold: Double = 0.6) -> [Match] {
        items.map { Match(item: $0, score: similarity(spoken, $0.name)) }
            .filter { $0.score >= threshold }
            .sorted { $0.score > $1.score }
    }

    public struct Resolution { public let item: Item?; public let ambiguous: [Item] }

    /// One clear winner, or nothing if none or ambiguous.
    public static func resolveItem(_ spoken: String, in items: [Item]) -> Resolution {
        let m = matchItem(spoken, in: items)
        if m.isEmpty { return Resolution(item: nil, ambiguous: []) }
        if m.count == 1 || m[0].score == 1 || m[0].score - m[1].score >= 0.25 {
            return Resolution(item: m[0].item, ambiguous: [])
        }
        return Resolution(item: nil, ambiguous: m.map { $0.item })
    }
}
