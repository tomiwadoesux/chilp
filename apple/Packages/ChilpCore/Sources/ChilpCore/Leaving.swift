import Foundation

/// The words that end a talk when said on their own: "stop", "bye", "that's all", "done". Inside a sentence they are ordinary
/// words and get written. A lone one in a written note (a poem, a text) could still be a line of it, so there it is written and
/// the app asks "Stop too?" (board 32e).
public enum Leaving {
    static let words: Set<String> = ["stop", "stop listening", "stop now", "okay stop", "ok stop", "bye", "goodbye", "bye bye", "that's all", "thats all", "that is all", "that's it", "thats it", "done", "i'm done", "im done", "all done", "that'll do", "thank you that's all", "thanks that's all", "over and out", "end"]

    /// The leaving word in `said`, when `said` is only that word (punctuation aside), else nil.
    public static func word(in said: String) -> String? {
        var t = said.lowercased().replacingOccurrences(of: "’", with: "'")
        t = t.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”'.,!?")))
        t = t.split(separator: " ").joined(separator: " ")
        return words.contains(t) ? t : nil
    }

    /// Whether a yes to "Stop too?" was said.
    public static func isYes(_ said: String) -> Bool {
        let t = said.lowercased().trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        return ["yes", "yeah", "yep", "yes please", "sure", "do", "stop"].contains(t) || t.hasPrefix("yes ")
    }
}
