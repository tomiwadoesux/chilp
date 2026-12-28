import Foundation
import FoundationModels
import ChilpCore

/// The on-device language model, through Apple's Foundation Models framework.
/// It only ever emits a short plan of operations; it never writes the list.
/// On phones without Apple Intelligence the router still handles everyday
/// phrasings, and the model-only cases come back as "noop" with a reason.
@Generable
struct PlannedOp {
    @Guide(description: "The operation", .anyOf(["add", "check", "uncheck", "remove", "rename", "move", "regroup", "clear", "undo", "noop"]))
    var op: String
    @Guide(description: "Item names. For add, the new names. For check, uncheck and remove, the exact names from the list.")
    var items: [String]
    @Guide(description: "For rename: the exact existing name")
    var from: String?
    @Guide(description: "For rename: the new name. For move: top or bottom")
    var to: String?
    @Guide(description: "For move: the exact existing name")
    var item: String?
    @Guide(description: "For regroup: section or none")
    var by: String?
    @Guide(description: "For noop: why nothing changes")
    var reason: String?
}

@Generable
struct Plan {
    @Guide(description: "The operations to apply, in order. Usually one.", .maximumCount(6))
    var ops: [PlannedOp]
}

@MainActor
final class IntentEngine {
    private var session: LanguageModelSession?
    private(set) var unavailableReason: String?

    /// Returns a one-line status for the UI.
    func prepare() async -> String {
        switch SystemLanguageModel.default.availability {
        case .available:
            session = LanguageModelSession(instructions: Prompt.instructions)
            unavailableReason = nil
            return "on-device model ready"
        case .unavailable(let reason):
            let why: String
            switch reason {
            case .deviceNotEligible: why = "this iPhone has no on-device model (needs iPhone 15 Pro or newer)"
            case .appleIntelligenceNotEnabled: why = "turn on Apple Intelligence in Settings"
            case .modelNotReady: why = "the on-device model is still downloading"
            @unknown default: why = "the on-device model is unavailable"
            }
            unavailableReason = why
            usingCloud = true
            return "using the cloud model (\(why))"
        }
    }

    /// Phones with no on-device model ask the cloud instead (Claude Haiku 5.5
    /// through the Chilp server). Only the words and the list are sent.
    static let cloudURL = URL(string: "https://chilp-server.vercel.app/api/intent")!
    private(set) var usingCloud = false

    private func cloudPlan(state: ListState, utterance: String) async -> [Op] {
        var req = URLRequest(url: Self.cloudURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: String] = ["said": utterance, "list": Ops.listForPrompt(state)]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let text = String(data: data, encoding: .utf8) else {
                unavailableReason = "the cloud model did not answer"
                return []
            }
            return Prompt.parse(json: text)
        } catch {
            unavailableReason = "no connection to the cloud model"
            return []
        }
    }

    func plan(state: ListState, utterance: String) async -> [Op] {
        guard let session else { return await cloudPlan(state: state, utterance: utterance) }
        do {
            let response = try await session.respond(to: Prompt.build(state: state, utterance: utterance), generating: Plan.self)
            return response.content.ops.compactMap(toOp)
        } catch {
            unavailableReason = "model error: \(error.localizedDescription)"
            return []
        }
    }

    // MARK: the cloud brain

    static let brainURL = URL(string: "https://chilp-server.vercel.app/api/brain")!

    /// What was said, understood by the cloud from what is on screen: a short list of actions. Nil when it did not answer.
    func brain(screen: String, said: String) async -> [Act]? {
        var req = URLRequest(url: Self.brainURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 7
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["screen": screen, "said": said])
        guard let (data, response) = try? await URLSession.shared.data(for: req), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let acts = Brain.parse(data)
        return acts.isEmpty ? nil : acts
    }

    // MARK: titles and tables

    /// True when the phone has its own language model. Then nothing said for a title goes anywhere.
    var onPhone: Bool { if case .available = SystemLanguageModel.default.availability { return true }; return false }

    static let noteURL = URL(string: "https://chilp-server.vercel.app/api/note")!

    private func ask(_ body: [String: Any]) async -> [String: Any]? {
        var req = URLRequest(url: Self.noteURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 9
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await URLSession.shared.data(for: req), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// A short title for what was said, or nothing when neither the phone nor the cloud could make one.
    func title(_ text: String) async -> String {
        if !onPhone { return await ask(["job": "title", "text": String(text.prefix(1500))])?["title"] as? String ?? "" }
        let namer = LanguageModelSession(instructions: """
        You name voice notes. Answer with the title only: two to four words saying what the note is about, in its own language. No quotes, no full stop.
        For "milk, eggs, tomatoes and coffee beans" the title is: Groceries
        For "The landlord wants the second half of the rent before the 15th, not after." the title is: Rent before the 15th
        """)
        let answer = try? await namer.respond(to: "Name this note:\n" + String(text.prefix(800)), options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 24))
        return answer?.content ?? ""
    }

    /// Spoken lines shared out over the columns of a table. Only the cloud does this; on the phone the simple way stands.
    func table(columns: [String], lines: [String]) async -> (columns: [String], rows: [[String]])? {
        guard !onPhone else { return nil }
        let named = columns.contains { !$0.isEmpty } ? columns : []
        guard let out = await ask(["job": "table", "columns": named, "lines": lines.prefix(30).map { String($0.prefix(400)) }]),
              let c = out["columns"] as? [String], let r = out["rows"] as? [[String]] else { return nil }
        return (c, r)
    }

    private func toOp(_ p: PlannedOp) -> Op? {
        let items = p.items.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        switch p.op {
        case "add": return items.isEmpty ? nil : .add(items.map { NewItem(name: $0) })
        case "check": return items.isEmpty ? nil : .check(items)
        case "uncheck": return items.isEmpty ? nil : .uncheck(items)
        case "remove": return items.isEmpty ? nil : .remove(items)
        case "rename":
            guard let f = p.from, let t = p.to else { return nil }
            return .rename(from: f, to: t)
        case "move":
            guard let i = p.item else { return nil }
            return .move(item: i, to: p.to == "bottom" ? .bottom : .top)
        case "regroup": return .regroup(by: p.by == "none" ? .flat : .section)
        case "clear": return .clear
        case "undo": return .undo
        case "noop": return .noop(reason: p.reason)
        default: return nil
        }
    }
}
