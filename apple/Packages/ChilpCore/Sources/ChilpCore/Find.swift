import Foundation

/// Finding notes from what somebody asks out loud: "what did I say about the landlord" looks for "landlord".
public enum Find {
    static let small: Set<String> = ["a", "about", "am", "an", "and", "any", "anything", "are", "at", "can", "could", "did", "do", "does", "find", "for", "from", "get", "had", "has", "have", "how", "i", "in", "is", "it", "its", "list", "lists", "look", "looking", "me", "mention", "mentioned", "my", "need", "needed", "note", "notes", "of", "on", "or", "please", "put", "said", "saved", "say", "search", "show", "some", "something", "tell", "that", "the", "their", "them", "there", "they", "thing", "things", "this", "to", "up", "us", "was", "we", "were", "what", "whats", "when", "where", "which", "who", "why", "with", "wrote", "write", "written", "you", "your"]

    /// The words worth looking for. When every word is a small one they are all kept, so "the who" still finds something.
    public static func words(_ asked: String) -> [String] {
        let all = asked.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" })
            .map { $0.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "") }.filter { !$0.isEmpty }
        let good = all.filter { !small.contains($0) }
        return good.isEmpty ? all : good
    }

    static func stem(_ w: String) -> String { w.count > 3 && w.hasSuffix("s") && !w.hasSuffix("ss") ? String(w.dropLast()) : w }

    /// Is this word of a note one of the words asked for? The start of a word counts, so it finds while you type.
    public static func same(_ word: String, _ asked: [String]) -> Bool {
        let w = word.lowercased().filter { $0.isLetter || $0.isNumber }
        return !w.isEmpty && asked.contains { w.hasPrefix(stem($0)) }
    }

    /// How well a note answers: its title counts more than its lines, and more different words count more than repeats. 0 is no match.
    public static func score(title: String, lines: [String], asked: [String]) -> Int {
        guard !asked.isEmpty else { return 0 }
        func has(_ text: String, _ a: String) -> Bool { text.split(whereSeparator: { $0 == " " || $0 == "\n" }).contains { same(String($0), [a]) } }
        var found = 0, points = 0
        for a in asked {
            let t = has(title, a), n = lines.filter { has($0, a) }.count
            if t || n > 0 { found += 1 }
            points += (t ? 6 : 0) + min(3, n)
        }
        return found == 0 || found * 2 < asked.count ? 0 : found * 10 + points
    }
}
