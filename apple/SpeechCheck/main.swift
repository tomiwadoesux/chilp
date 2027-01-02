// Runs Apple's new speech engine twice, the way the app does, to see what the second talk does.
// usage: speechcheck <audio file> reuse|fresh|tap
import Foundation
import AVFoundation
import Speech

func line(_ s: String) { print(s); fflush(stdout) }

func make() -> SpeechTranscriber {
    SpeechTranscriber(locale: Locale(identifier: "en-US"), transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
}

func talk(_ n: Int, _ t: SpeechTranscriber, _ url: URL) async throws {
    let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
    line("talk \(n): format \(String(describing: format))")
    let a = SpeechAnalyzer(modules: [t])
    line("talk \(n): analyzer made")
    let (sequence, builder) = AsyncStream<AnalyzerInput>.makeStream()
    let results = Task { () -> String in
        var all = ""
        do { for try await r in t.results where r.isFinal { all += String(r.text.characters) } } catch { line("talk \(n): results threw \(error)") }
        return all
    }
    try await a.start(inputSequence: sequence)
    line("talk \(n): started")
    let file = try AVAudioFile(forReading: url)
    let conv = AVAudioConverter(from: file.processingFormat, to: format!)!
    let step = AVAudioFrameCount(file.processingFormat.sampleRate / 10)
    while true {
        let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: step)!
        try? file.read(into: buf, frameCount: step)
        if buf.frameLength == 0 { break }
        let out = AVAudioPCMBuffer(pcmFormat: format!, frameCapacity: AVAudioFrameCount(format!.sampleRate / 10) + 64)!
        var used = false
        conv.convert(to: out, error: nil) { _, st in
            if used { st.pointee = .noDataNow; return nil }
            used = true; st.pointee = .haveData; return buf
        }
        if out.frameLength > 0 { builder.yield(AnalyzerInput(buffer: out)) }
    }
    builder.finish()
    try await a.finalizeAndFinishThroughEndOfInput()
    line("talk \(n): heard “\(await results.value)”")
}

/// Without the speech files nothing is heard, but the engine's own checks on how it is used still run.
func bare(_ n: Int, _ t: SpeechTranscriber) async {
    line("bare \(n): making")
    let a = SpeechAnalyzer(modules: [t])
    let (sequence, builder) = AsyncStream<AnalyzerInput>.makeStream()
    let results = Task { () -> String in
        do { for try await r in t.results { _ = r } ; return "ended" } catch { return "threw \(error)" }
    }
    do { try await a.start(inputSequence: sequence); line("bare \(n): started") } catch { line("bare \(n): start threw \(error)") }
    builder.finish()
    do { try await a.finalizeAndFinishThroughEndOfInput(); line("bare \(n): finished") } catch { line("bare \(n): finish threw \(error)") }
    line("bare \(n): results \(await results.value)")
}

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let mode = CommandLine.arguments[2]
line("mode \(mode), available \(SpeechTranscriber.isAvailable), locales \(await SpeechTranscriber.supportedLocales.count)")
let first = make()
do {
    if let r = try await AssetInventory.assetInstallationRequest(supporting: [first]) { line("getting the speech files"); try await r.downloadAndInstall() }
    line("status \(await AssetInventory.status(forModules: [first]))")
    for n in 1...3 { try await talk(n, mode == "reuse" ? first : (n == 1 ? first : make()), url) }
    line("all three talks done")
} catch { line("threw: \(error)") }
if mode == "bare-reuse" { let t = make(); for n in 1...3 { await bare(n, t) } }
if mode == "bare-fresh" { for n in 1...3 { await bare(n, make()) } }
if mode == "bare-two" { let t = make(); let a = SpeechAnalyzer(modules: [t]); let b = SpeechAnalyzer(modules: [t]); line("two analyzers on one module: \(a) \(b)"); try? await Task.sleep(for: .seconds(2)) }
line("end")
