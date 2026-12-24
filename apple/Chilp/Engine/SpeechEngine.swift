import Foundation
import AVFoundation
import Speech

/// Speech to text. Apple's SpeechAnalyzer (iOS 26) where the phone supports it, and the older
/// SFSpeechRecognizer everywhere else. Both stream words while the person is still talking.
/// `onLive` gets the words not yet handed over; `onSegment` gets each finished phrase.
@MainActor
final class SpeechEngine {
    private let engine = AVAudioEngine()
    private var tapped = false

    // SpeechAnalyzer
    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var analyzerFormat: AVAudioFormat?
    private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var volatileText = ""

    // SFSpeechRecognizer
    private var useLegacy = false
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var legacyWords: [String] = []
    private var legacyCommitted = 0
    private var pauseTask: Task<Void, Never>?

    private var onLive: (String) -> Void = { _ in }
    private var onSegment: (String) -> Void = { _ in }
    private(set) var assetError: String?
    var engineName: String { useLegacy ? "classic" : "analyzer" }

    /// Get the on-device speech files in place. Safe to call more than once; never asks for the microphone.
    func prepareAssets() async {
        if transcriber != nil || useLegacy { return }
        let locale = Locale(identifier: "en-US")
        let supported = await SpeechTranscriber.supportedLocales
        guard SpeechTranscriber.isAvailable, supported.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else {
            useLegacy = true; assetError = "This phone uses the classic speech engine"; return
        }
        let t = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        do {
            try? await AssetInventory.reserve(locale: locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [t]) {
                try await request.downloadAndInstall()
            }
            assetError = nil
            transcriber = t
            analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
        } catch {
            assetError = error.localizedDescription
            useLegacy = true
        }
    }

    /// Microphone permission, speech permission, and the speech files.
    func prepare() async throws {
        let granted = await AVAudioApplication.requestRecordPermission()
        if !granted { throw EngineError("Microphone access was not allowed") }
        await prepareAssets()
        if useLegacy { try await prepareLegacy() }
    }

    private func prepareLegacy() async throws {
        let status = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard status == .authorized else { throw EngineError("Speech recognition was not allowed") }
        recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard recognizer != nil else { throw EngineError("Speech is not available on this phone") }
    }

    func start(onLive: @escaping (String) -> Void, onSegment: @escaping (String) -> Void) async throws {
        self.onLive = onLive; self.onSegment = onSegment
        teardown()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        if !useLegacy {
            do { try await startAnalyzer(); return }
            catch {
                // The new engine refused: fall back for good, rather than fail every press.
                teardown()
                useLegacy = true
                assetError = error.localizedDescription
            }
        }
        if recognizer == nil { try await prepareLegacy() }
        try startLegacy()
    }

    private func startAnalyzer() async throws {
        guard let t = transcriber else { throw EngineError("Speech not ready") }
        volatileText = ""
        let a = SpeechAnalyzer(modules: [t])
        analyzer = a
        let (sequence, builder) = AsyncStream<AnalyzerInput>.makeStream()
        inputBuilder = builder

        resultsTask = Task { [weak self] in
            do {
                for try await result in t.results {
                    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let self else { return }
                    if result.isFinal {
                        self.volatileText = ""
                        self.onLive("")
                        if !text.isEmpty { self.onSegment(text) }
                    } else {
                        self.volatileText = text
                        self.onLive(text)
                    }
                }
            } catch { }
        }

        let input = engine.inputNode
        let micFormat = input.outputFormat(forBus: 0)
        guard micFormat.sampleRate > 0, micFormat.channelCount > 0 else { throw EngineError("The microphone gave no audio format") }
        let target = analyzerFormat ?? micFormat
        let conv = AVAudioConverter(from: micFormat, to: target)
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
        tapped = true
        engine.prepare()
        try engine.start()
        try await a.start(inputSequence: sequence)
    }

    private func startLegacy() throws {
        guard let recognizer, recognizer.isAvailable else { throw EngineError("Speech is not available right now") }
        legacyWords = []; legacyCommitted = 0
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = false
        request = req
        recognition = recognizer.recognitionTask(with: req) { [weak self] result, _ in
            guard let result else { return }
            let words = result.bestTranscription.formattedString.split(separator: " ").map(String.init)
            Task { @MainActor in self?.legacyHeard(words) }
        }
        let input = engine.inputNode
        let micFormat = input.outputFormat(forBus: 0)
        guard micFormat.sampleRate > 0, micFormat.channelCount > 0 else { throw EngineError("The microphone gave no audio format") }
        input.installTap(onBus: 0, bufferSize: 2048, format: micFormat) { buffer, _ in req.append(buffer) }
        tapped = true
        engine.prepare()
        try engine.start()
    }

    /// The classic engine has no "final" marker mid-speech, so a pause of about a second ends a phrase.
    private func legacyHeard(_ words: [String]) {
        guard request != nil else { return }
        legacyWords = words
        if legacyCommitted > words.count { legacyCommitted = words.count }
        onLive(words.dropFirst(legacyCommitted).joined(separator: " "))
        pauseTask?.cancel()
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled, let self, self.request != nil else { return }
            let tail = self.legacyWords.dropFirst(self.legacyCommitted).joined(separator: " ")
            guard !tail.isEmpty else { return }
            self.legacyCommitted = self.legacyWords.count
            self.onLive("")
            self.onSegment(tail)
        }
    }

    private func teardown() {
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        if engine.isRunning { engine.stop() }
        inputBuilder?.finish(); inputBuilder = nil
        resultsTask?.cancel(); resultsTask = nil
        analyzer = nil
        pauseTask?.cancel(); pauseTask = nil
        request?.endAudio(); request = nil
        recognition?.cancel(); recognition = nil
    }

    /// Stop capture, finish transcription, return the words not yet handed over.
    func stop() async -> String {
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        if engine.isRunning { engine.stop() }
        var rest = ""
        if useLegacy {
            pauseTask?.cancel(); pauseTask = nil
            request?.endAudio()
            try? await Task.sleep(for: .milliseconds(350))
            rest = legacyWords.dropFirst(legacyCommitted).joined(separator: " ")
            request = nil
            recognition?.finish(); recognition = nil
        } else {
            inputBuilder?.finish(); inputBuilder = nil
            try? await analyzer?.finalizeAndFinishThroughEndOfInput()
            await resultsTask?.value
            resultsTask = nil
            analyzer = nil
            rest = volatileText
            volatileText = ""
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return rest.split(separator: " ").joined(separator: " ")
    }
}

struct EngineError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
