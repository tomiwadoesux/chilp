import Foundation

/// Things you can say that act on the app itself, not on the list in front of you.
public enum AppCommand: Equatable, Sendable {
    case open(String)                 // a folder or a note, by name
    case home
    case back
    case recent
    case newList(title: String?, folder: String?)
    case newNote(kind: String, title: String?, folder: String?)   // kind is "text" or "poem"
    case newFolder(String)
    case newShelf(String)
    case shelves
    case shelve(stack: String?, shelf: String)   // no stack: the one in view
    case pin
    case unpin
    case move(String)                 // move this note to a folder
    case search(String)
    case renameNote(String)
}

public enum AppCommands {
    /// The app command in an utterance, or nil when it is ordinary list talk.
    /// A short order on its own ("open music", "open a new note", "go home"), not a compound request that needs the brain.
    public static func plain(_ text: String) -> AppCommand? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if Router.test("\\b(?:and|then|also|with|plus)\\b|[,;]", t.lowercased()) || t.split(separator: " ").count > 8 { return nil }
        return parse(t)
    }

    public static func parse(_ text: String) -> AppCommand? {
        var s = Router.replace("[.!?,]+$", in: text.trimmingCharacters(in: .whitespacesAndNewlines), with: "")
        s = Router.stripLeading(s)
        s = Router.replace("\\s+please$", in: s, with: "")
        s = Router.replace("\\s+", in: s, with: " ")
        let lower = s.lowercased()
        if lower.isEmpty { return nil }

        if Router.test("^(?:(?:go|take me) )?(?:back )?home$|^(?:show|open)(?: me)?(?: the| my)? (?:home|folders|stacks)$", lower) { return .home }
        if Router.test("^(?:go )?back$", lower) { return .back }
        if Router.test("^(?:show|open)(?: me)?(?: the| my| all)? recent(?: notes)?$|^see all recent$", lower) { return .recent }

        if let m = Router.match("^(?:new|create|make|start|add)(?: a| an)?(?: new)? folder(?: called| named| for)? (.+)$", lower) {
            return .newFolder(title(m[1]))
        }
        // A stack is what a folder is called on screen. "Add a stack of plates" is still something to buy.
        if let m = Router.match("^(?:(?:new|create|make|start)(?: a| an)?(?: new)?|add(?: a| an)? new) stack(?: called| named| for)? (?!of\\b)(.+)$|^add(?: a| an)? stack (?:called|named) (.+)$", lower) {
            return .newFolder(title(m[1].isEmpty ? m[2] : m[1]))
        }
        // A shelf holds stacks.
        if Router.test("^(?:show|open|see)(?: me)?(?: the| my| all)?(?: the| my)? (?:shelves|cases)$", lower) { return .shelves }
        if let m = Router.match("^(?:(?:new|create|make|start)(?: a| an)?(?: new)?|add(?: a| an)? new) (?:shelf|case)(?: called| named| for)?,? (.+)$|^add(?: a| an)? (?:shelf|case) (?:called|named) (.+)$", lower) {
            return .newShelf(title(m[1].isEmpty ? m[2] : m[1]))
        }
        if let m = Router.match("^(?:put|move|add|stand) (?:(?:this|that|it)(?: stack)?|(?:the |my )?(.+?)(?: stack)?) (?:on|onto|to|in|into)(?: the| my)? (?:(.+?) (?:shelf|case)|(?:shelf|case) (.+))$", lower) {
            return .shelve(stack: m[1].isEmpty ? nil : m[1], shelf: title(m[2].isEmpty ? m[3] : m[2]))
        }
        // "new list" is a checklist, "new note" is plain text, "new poem" keeps its line breaks.
        if let m = Router.match("^(?:open(?: a| an)? new|(?:new|create|make|start)(?: a| an)?(?: new)?) (list|note|poem)(?: (?:called |named |for )?(.+?))??(?: in(?: the| my)? (.+?)(?: folder| stack)?)?$", lower) {
            let t: String? = m[2].isEmpty ? nil : title(m[2])
            let f: String? = m[3].isEmpty ? nil : title(m[3])
            if m[1] == "list" { return .newList(title: t, folder: f) }
            return .newNote(kind: m[1] == "poem" ? "poem" : "text", title: t, folder: f)
        }

        if Router.test("^pin(?: (?:this|that|it))?(?: note| list| one)?$", lower) { return .pin }
        if Router.test("^unpin(?: (?:this|that|it))?(?: note| list| one)?$", lower) { return .unpin }

        if let m = Router.match("^(?:move|put|file|send) (?:this|that|it)(?: note| list| one)? (?:to|in|into|under)(?: the| my)? (.+?)(?: folder| stack)?$", lower) {
            if Router.test("^(?:top|bottom|start|end)$", m[1]) { return nil }   // "move it to the top" is list talk
            return .move(title(m[1]))
        }

        if let m = Router.match("^(?:where did i (?:say|write|put|mention)|what did i say about|find|search(?: for)?|look for|look up)(?: something| anything)?(?: about)?(?: the| my)? (.+)$", lower) {
            return .search(m[1])
        }

        if let m = Router.match("^(?:rename|call|name|title) (?:this|that|it)(?: note| list| one)?(?: to| as)? (.+)$", lower) {
            return .renameNote(title(m[1]))
        }
        if let m = Router.match("^(?:the )?(?:title|name) (?:of |for )?(?:this|that|the|it)?(?: note| list| poem| one)? (?:is|should be|will be)(?: called)? (.+)$|^(?:this|the) (?:note|list|poem) is (?:called|named|titled) (.+)$|^(?:title|name)(?: it)?:? (.+)$", lower) {
            let t = [m[1], m[2], m[3]].first { !$0.isEmpty } ?? ""
            if !t.isEmpty { return .renameNote(title(t)) }
        }

        if let m = Router.match("^(?:open|show(?: me)?|go to|take me to)(?: the| my)? (.+?)(?: folder| stack| list| note)?$", lower) {
            return .open(m[1])
        }
        return nil
    }

    /// "greek recipes" -> "Greek recipes"
    static func title(_ s: String) -> String {
        guard let f = s.first else { return s }
        return f.uppercased() + s.dropFirst()
    }

    /// Best match for a spoken name among real names: exact, then starts-with, then contains.
    public static func resolve(_ spoken: String, in names: [String]) -> String? {
        let q = Fuzzy.tokens(spoken).joined(separator: " ")
        if q.isEmpty { return nil }
        let keyed = names.map { (name: $0, key: Fuzzy.tokens($0).joined(separator: " ")) }
        if let hit = keyed.first(where: { $0.key == q }) { return hit.name }
        if let hit = keyed.first(where: { $0.key.hasPrefix(q) || q.hasPrefix($0.key) && !$0.key.isEmpty }) { return hit.name }
        if let hit = keyed.first(where: { $0.key.contains(q) }) { return hit.name }
        return nil
    }
}
