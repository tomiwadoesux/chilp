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
