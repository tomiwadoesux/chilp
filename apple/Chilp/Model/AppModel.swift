import Foundation
import Observation
import ChilpCore

struct Note: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.lowercased()
    var title: String
    var folder: String
    var list: ListState
    var updatedAt: Date = .now
}

enum Phase: Equatable { case booting, idle, listening, transcribing, thinking, error(String) }

struct Turn: Codable {
    var at: Date
    var said: String
    var before: [String]
    var ops: [String]
    var rejected: [String]
    var after: [String]
    var timing: Timing
}

@MainActor
@Observable
final class AppModel {
    var notes: [Note] = []
    var openNoteId: String?
    var phase: Phase = .booting
    var transcript = ""
    var liveTranscript = ""
    var lastTiming: Timing?
    var lastNote = ""
    var tick = 0
    var warn = 0
    var turns = 0
    var modelStatus = "checking the on-device model"

    private var history: [String: [ListState]] = [:]
    let speech = SpeechEngine()
    let intent = IntentEngine()

    var openNote: Note? { notes.first { $0.id == openNoteId } }
    var folders: [(name: String, count: Int)] {
        var seen: [String: Int] = [:]
        for n in notes { seen[n.folder, default: 0] += 1 }
        return seen.keys.sorted().map { ($0, seen[$0]!) }
    }

    // MARK: boot and persistence

    private var file: URL { URL.documentsDirectory.appending(path: "notes.json") }
    private var logFile: URL { URL.documentsDirectory.appending(path: "sessions.jsonl") }

    func boot() async {
        load()
        if notes.isEmpty {
            notes = [Note(title: "Grocery list", folder: "Lists", list: ListState(title: "Grocery list"))]
            save()
        }
        // The language model is checked even when speech setup fails, so one
        // problem never hides the other.
        modelStatus = await intent.prepare()
        do {
            try await speech.prepare()
            phase = .idle
        } catch {
            phase = .error("Speech: \(error.localizedDescription)")
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: file), let n = try? JSONDecoder().decode([Note].self, from: data) else { return }
        notes = n
    }

    func save() {
        if let data = try? JSONEncoder().encode(notes) { try? data.write(to: file, options: .atomic) }
    }

    func open(_ note: Note) { openNoteId = note.id }

    // MARK: the loop

    func pressDown() {
        guard phase == .idle, openNote != nil else { return }
        transcript = ""; liveTranscript = ""; lastNote = ""
        Task {
            do {
                try await speech.start { [weak self] live in self?.liveTranscript = live }
                phase = .listening
                tick += 1
            } catch {
                phase = .error("Mic: \(error.localizedDescription)")
                try? await Task.sleep(for: .seconds(2))
                phase = .idle
            }
        }
    }

    func pressUp() {
        guard phase == .listening else { return }
        phase = .transcribing
        Task {
            let t0 = Date()
            let said = await speech.stop()
            let sttMs = Int(Date().timeIntervalSince(t0) * 1000)
            transcript = said
            guard !said.isEmpty, let note = openNote, let idx = notes.firstIndex(where: { $0.id == note.id }) else { phase = .idle; return }
            phase = .thinking
            let before = note.list
            let hist = history[note.id] ?? []
            let result = await Pipeline.handle(said, state: before, history: hist, intent: intent, sttMs: sttMs)
            notes[idx].list = result.result.state
            notes[idx].updatedAt = .now
            history[note.id] = result.result.history
            lastTiming = result.timing
            lastNote = result.note
            turns += 1
            save()
            log(before: before, result: result, said: said)
            if result.result.applied.contains(where: { $0.kind != "noop" }) { tick += 1 } else { warn += 1 }
            phase = .idle
        }
    }

    func log(before: ListState, result: Pipeline.Outcome, said: String) {
        let turn = Turn(
            at: .now, said: said,
            before: before.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name },
            ops: result.ops.map { "\($0)" },
            rejected: result.result.rejected.map { $0.reason },
            after: result.result.state.items.map { ($0.checked ? "[x] " : "[ ] ") + $0.name },
            timing: result.timing)
        guard var data = try? JSONEncoder().encode(turn) else { return }
        data.append(0x0A)
        if let h = try? FileHandle(forWritingTo: logFile) { h.seekToEndOfFile(); h.write(data); try? h.close() }
        else { try? data.write(to: logFile) }
    }

    func logText() -> String { (try? String(contentsOf: logFile, encoding: .utf8)) ?? "" }

    func clearOpen() {
        guard let note = openNote, let idx = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[idx].list.items = []
        history[note.id] = []
        save()
    }
}
