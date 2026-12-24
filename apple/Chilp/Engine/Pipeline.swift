import Foundation
import ChilpCore

/// Transcript in, edited list out. Code first; the model only when code is unsure.
enum Pipeline {
    struct Outcome {
        var ops: [Op]
        var result: OpResult
        var timing: Timing
        var note: String
    }

    @MainActor
    static func handle(_ said: String, state: ListState, history: [ListState], intent: IntentEngine, sttMs: Int) async -> Outcome {
        let t0 = Date()
        var ops = Router.route(said, pointers: Pointers(state.items))
        let routeMs = Int(Date().timeIntervalSince(t0) * 1000)
        var source: Source = .code
        var modelMs: Int? = nil

        if ops == nil {
            source = .model
            let t1 = Date()
            let planned = await intent.plan(state: state, utterance: said)
            modelMs = Int(Date().timeIntervalSince(t1) * 1000)
            ops = planned.isEmpty ? [.noop(reason: intent.unavailableReason ?? "the model gave nothing")] : planned
        }

        let r = Ops.apply(ops!, to: state, history: history)
        let total = Int(Date().timeIntervalSince(t0) * 1000) + sttMs
        var note = r.rejected.map { $0.reason }.joined(separator: "; ")
        if note.isEmpty, case .noop(let reason)? = ops!.first { note = reason ?? "nothing to change" }
        return Outcome(ops: ops!, result: r, timing: Timing(sttMs: sttMs, routeMs: routeMs, modelMs: modelMs, totalMs: total, source: source), note: note)
    }
}
