import Foundation
import AVFoundation
import Speech

/// Speech to text on the phone, with Apple's SpeechAnalyzer (iOS 26).
/// Audio is captured only while the button is held. Nothing leaves the device.
@MainActor
final class SpeechEngine {
    private let engine = AVAudioEngine()
    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var analyzerFormat: AVAudioFormat?
    private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var converter: AVAudioConverter?
    private var finalText = ""
    private var volatileText = ""

    /// Get the on-device speech files in place. Safe to call more than once; never asks for the microphone.
    func prepareAssets() async {
        if transcriber != nil { return }
        let locale = Locale(identifier: "en-US")
        let t = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        do {
            // The app must reserve the language before iOS will report or download its speech assets.
            try? await AssetInventory.reserve(locale: locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [t]) {
                try await request.downloadAndInstall()
            }
            assetError = nil
        } catch {
            assetError = error.localizedDescription
        }
        transcriber = t
        analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
    }

    private(set) var assetError: String?

    /// Microphone permission plus the speech files.
    func prepare() async throws {
        let granted = await AVAudioApplication.requestRecordPermission()
        if !granted { throw EngineError("Microphone access was not allowed") }
        await prepareAssets()
    }

    func start(onLive: @escaping (String) -> Void) async throws {
        guard let t = transcriber else { throw EngineError("Speech not ready") }
        finalText = ""; volatileText = ""

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let a = SpeechAnalyzer(modules: [t])
        analyzer = a
        let (sequence, builder) = AsyncStream<AnalyzerInput>.makeStream()
        inputBuilder = builder

        resultsTask = Task { [weak self] in
            do {
                for try await result in t.results {
                    let text = String(result.text.characters)
                    await MainActor.run {
                        guard let self else { return }
                        if result.isFinal { self.finalText += (self.finalText.isEmpty ? "" : " ") + text; self.volatileText = "" }
                        else { self.volatileText = text }
                        onLive((self.finalText + " " + self.volatileText).trimmingCharacters(in: .whitespaces))
                    }
                }
            } catch { }
        }

        let input = engine.inputNode
        let micFormat = input.outputFormat(forBus: 0)
        let target = analyzerFormat ?? micFormat
        converter = AVAudioConverter(from: micFormat, to: target)
        let conv = converter
        input.installTap(onBus: 0, bufferSize: 4096, format: micFormat) { buffer, _ in
            guard let conv else { builder.yield(AnalyzerInput(buffer: buffer)); return }
            let ratio = target.sampleRate / micFormat.sampleRate
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
            var consumed = false
            var error: NSError?
            let status = conv.convert(to: out, error: &error) { _, outStatus in
                if consumed { outStatus.pointee = .noDataNow; return nil }
                consumed = true
                outStatus.pointee = .haveData
                return buffer
            }
            if status != .error, out.frameLength > 0 { builder.yield(AnalyzerInput(buffer: out)) }
        }
        engine.prepare()
        try engine.start()
        try await a.start(inputSequence: sequence)
    }

    /// Stop capture, finish transcription, return the text.
    func stop() async -> String {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        inputBuilder?.finish()
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        await resultsTask?.value
        resultsTask = nil
        analyzer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let text = finalText.isEmpty ? volatileText : finalText
        return text.split(separator: " ").joined(separator: " ")
    }
}

struct EngineError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
