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
    /// The microphone tap writes into whatever request is current, so recognition can restart without a gap.
    private let feed = LegacyFeed()
    private var legacyBusted = 0
    private var onDeviceOnly = true
    private var recognition: SFSpeechRecognitionTask?
    private var legacyWords: [String] = []
    private var legacyCommitted = 0
    private var pauseTask: Task<Void, Never>?

    private var onLive: (String) -> Void = { _ in }
    private var onSegment: (String) -> Void = { _ in }
    private var onFail: (String) -> Void = { _ in }
    private var clipTask: Task<Void, Never>?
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

    func start(onLive: @escaping (String) -> Void, onSegment: @escaping (String) -> Void, onFail: @escaping (String) -> Void) async throws {
        self.onLive = onLive; self.onSegment = onSegment; self.onFail = onFail
        teardown()
        #if DEBUG
        if replayWords() { return }
        #endif
        if clipFile == nil { try openSession() }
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
        #if DEBUG
        NSLog("SPEECH-CLASSIC onDevice=%d available=%d", recognizer!.supportsOnDeviceRecognition ? 1 : 0, recognizer!.isAvailable ? 1 : 0)
        #endif
        try startLegacy()
    }

    /// Called as a finger lands on the mic, so the session is set up before it is asked to start.
    func warm() {
        guard clipFile == nil else { return }
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord { try? session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth]) }
        // Recording silences the phone's haptics unless this is on.
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
    }

    private func openSession() throws {
        let session = AVAudioSession.sharedInstance()
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers, .defaultToSpeaker, .allowBluetooth])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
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

        if let clip = clipFile {
            try await a.start(inputSequence: sequence)
            let target = analyzerFormat
            playClip(clip, as: target) { builder.yield(AnalyzerInput(buffer: $0)) }
            return
        }
        let input = engine.inputNode
        let micFormat = input.outputFormat(forBus: 0)
        guard micFormat.sampleRate > 0, micFormat.channelCount > 0 else { throw EngineError("The microphone gave no audio format") }
        let target = analyzerFormat ?? micFormat
        let conv = AVAudioConverter(from: micFormat, to: target)
        input.installTap(onBus: 0, bufferSize: 4096, format: micFormat) { buffer, _ in
            VoiceLevel.hear(buffer)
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
        legacyBusted = 0
        listenLegacy(recognizer)
        if let clip = clipFile { playClip(clip, as: nil) { [feed] in feed.append($0) }; return }
        let input = engine.inputNode
        let micFormat = input.outputFormat(forBus: 0)
        guard micFormat.sampleRate > 0, micFormat.channelCount > 0 else { throw EngineError("The microphone gave no audio format") }
        input.installTap(onBus: 0, bufferSize: 2048, format: micFormat) { [feed] buffer, _ in VoiceLevel.hear(buffer); feed.append(buffer) }
        tapped = true
        engine.prepare()
        try engine.start()
    }

    /// One recognition request. Apple ends these after about a minute, or on an error, so a new one takes over while the mic is on.
    private func listenLegacy(_ recognizer: SFSpeechRecognizer) {
        legacyWords = []; legacyCommitted = 0
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true   // commas are what tell one item from the next
        req.requiresOnDeviceRecognition = onDeviceOnly && recognizer.supportsOnDeviceRecognition
        request = req
        feed.request = req
        recognition = recognizer.recognitionTask(with: req) { [weak self, weak req] result, error in
            let words = result?.bestTranscription.formattedString.split(separator: " ").map(String.init)
            let ended = result?.isFinal ?? false
            let failed = error?.localizedDescription
            Task { @MainActor in
                guard let self, let req, self.request === req else { return }
                if let words, !words.isEmpty { self.legacyBusted = 0; self.legacyHeard(words) }
                if ended || failed != nil { self.legacyEnded(failed) }
            }
        }
    }

    private func legacyEnded(_ failure: String?) {
        guard request != nil, let recognizer else { return }
        commitLegacy()
        if let failure {
            legacyBusted += 1
            #if DEBUG
            NSLog("SPEECH-ERROR %@ onDevice=%d", failure, onDeviceOnly ? 1 : 0)
            UserDefaults.standard.set(failure, forKey: "speechError")
            #endif
            // The phone's own model can be missing; Apple's server is the second try. After that, say so instead of listening forever.
            if onDeviceOnly { onDeviceOnly = false }
            else if legacyBusted >= 3 { onFail(failure); return }
        }
        listenLegacy(recognizer)
    }

    private func commitLegacy() {
        let tail = legacyWords.dropFirst(legacyCommitted).joined(separator: " ")
        legacyCommitted = legacyWords.count
        guard !tail.isEmpty else { return }
        onLive("")
        onSegment(tail)
    }

    /// The classic engine has no "final" marker mid-speech, so a pause of about a second ends a phrase.
    private func legacyHeard(_ words: [String]) {
        // After a pause it may start its text over. Keep what was heard before and count from zero again.
        if words.count < legacyWords.count, words.first?.lowercased() != legacyWords.first?.lowercased() || words.count < legacyCommitted {
            commitLegacy()
            legacyCommitted = 0
        }
        legacyWords = words
        if legacyCommitted > words.count { legacyCommitted = words.count }
        onLive(words.dropFirst(legacyCommitted).joined(separator: " "))
        pauseTask?.cancel()
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1000))
            guard !Task.isCancelled, let self, self.request != nil else { return }
            self.commitLegacy()
        }
    }

    // MARK: test voice (debug builds only)

    /// A recorded voice in place of the microphone, for filming on the simulator, which has no voice of its own.
    private var clipFile: URL? {
        #if DEBUG
        guard let p = UserDefaults.standard.string(forKey: "speechClip"), FileManager.default.fileExists(atPath: p) else { return nil }
        return URL(fileURLWithPath: p)
        #else
        return nil
        #endif
    }

    /// Hand the clip over in tenth-of-a-second pieces at the speed it was spoken, exactly as the microphone would.
    private func playClip(_ url: URL, as target: AVAudioFormat?, to sink: @escaping (AVAudioPCMBuffer) -> Void) {
        #if DEBUG
        clipTask = Task { [weak self] in
            guard let file = try? AVAudioFile(forReading: url) else { self?.onFail("Clip unreadable"); return }
            let format = file.processingFormat
            let step = AVAudioFrameCount(format.sampleRate / 10)
            let conv = target.flatMap { AVAudioConverter(from: format, to: $0) }
            while !Task.isCancelled {
                guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: step) else { return }
                try? file.read(into: buf, frameCount: step)
                if buf.frameLength == 0 {   // the clip is over: silence, like a quiet room
                    buf.frameLength = step
                    if let d = buf.floatChannelData { for c in 0..<Int(format.channelCount) { memset(d[c], 0, Int(step) * 4) } }
                }
                VoiceLevel.hear(buf)
                if let conv, let target, let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(target.sampleRate / 10) + 64) {
                    var used = false
                    conv.convert(to: out, error: nil) { _, st in
                        if used { st.pointee = .noDataNow; return nil }
                        used = true; st.pointee = .haveData; return buf
                    }
                    if out.frameLength > 0 { sink(out) }
                } else { sink(buf) }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        #endif
    }

    #if DEBUG
    /// Timed words with no recogniser at all: "add milk and eggs|tick milk". Simulated, and labelled so wherever it is shown.
    /// "speechTurns" holds what is said each time the mic is turned on: "add butter||remove the last two".
    private static var turn = 0
    private func replayWords() -> Bool {
        var words = UserDefaults.standard.string(forKey: "speechWords") ?? ""
        if let all = UserDefaults.standard.string(forKey: "speechTurns")?.components(separatedBy: "||"), !all.isEmpty { words = all[min(Self.turn, all.count - 1)]; Self.turn += 1 }
        let script = words
        guard !script.isEmpty else { return false }
        clipTask = Task { [weak self] in
            for phrase in script.split(separator: "|") {
                try? await Task.sleep(for: .milliseconds(700))
                var soFar: [String] = []
                for w in phrase.split(separator: " ") {
                    soFar.append(String(w))
                    if Task.isCancelled { return }
                    self?.onLive(soFar.joined(separator: " "))
                    try? await Task.sleep(for: .milliseconds(230))
                }
                try? await Task.sleep(for: .milliseconds(600))
                if Task.isCancelled { return }
                self?.onLive("")
                self?.onSegment(soFar.joined(separator: " "))
            }
        }
        return true
    }
    #endif

    private func teardown() {
        clipTask?.cancel(); clipTask = nil
        feed.request = nil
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
        clipTask?.cancel(); clipTask = nil
        feed.request = nil
        if tapped { engine.inputNode.removeTap(onBus: 0); tapped = false }
        if engine.isRunning { engine.stop() }
        var rest = ""
        if useLegacy {
            pauseTask?.cancel(); pauseTask = nil
            request?.endAudio()
            try? await Task.sleep(for: .milliseconds(350))
            rest = legacyWords.dropFirst(legacyCommitted).joined(separator: " ")
            request = nil
            recognition?.cancel(); recognition = nil
        } else {
            inputBuilder?.finish(); inputBuilder = nil
            try? await analyzer?.finalizeAndFinishThroughEndOfInput()
            await resultsTask?.value
            resultsTask = nil
            analyzer = nil
            rest = volatileText
            volatileText = ""
        }
        if clipFile == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        return rest.split(separator: " ").joined(separator: " ")
    }
}

/// Where microphone buffers go. Written from the audio thread, so the request sits behind a lock.
final class LegacyFeed: @unchecked Sendable {
    private let lock = NSLock()
    private var current: SFSpeechAudioBufferRecognitionRequest?
    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.lock(); defer { lock.unlock() }; return current }
        set { lock.lock(); current = newValue; lock.unlock() }
    }
    func append(_ b: AVAudioPCMBuffer) { request?.append(b) }
}

struct EngineError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
