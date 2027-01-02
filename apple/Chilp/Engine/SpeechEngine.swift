import Foundation
import AVFoundation
import Speech

/// Speech to text. Apple's SpeechAnalyzer (iOS 26) where the phone supports it, and the older
/// SFSpeechRecognizer everywhere else. Both stream words while the person is still talking.
/// `onLive` gets the words not yet handed over; `onSegment` gets each finished phrase.
@MainActor
final class SpeechEngine {
    /// The microphone for the talk going on now. A new one each time, so nothing is left over from the last talk.
    private var mic: Microphone?
    /// Goes up each time the mic is turned on. Anything that comes back from an older talk is ignored.
    private var talk = 0

    // SpeechAnalyzer
    /// The speech files are on the phone and the new engine can be used.
    private var analyzerReady = false
    private var analyzerRefused = 0
    private var analyzer: SpeechAnalyzer?
    private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    private var resultsTask: Task<Void, Never>?
    private var volatileText = ""
    /// The start of the phrase already handed to the brain before Apple called it final.
    private var earlyGiven = ""

    // SFSpeechRecognizer
    private var useLegacy = false
    /// The older engine has the talk going on now.
    private var classicNow = false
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
    var engineName: String { useLegacy || classicNow ? "classic" : "analyzer" }

    /// Get the on-device speech files in place. Safe to call more than once; never asks for the microphone.
    func prepareAssets() async {
        if analyzerReady || useLegacy { return }
        let locale = Locale(identifier: "en-US")
        let supported = await SpeechTranscriber.supportedLocales
        guard SpeechTranscriber.isAvailable, supported.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else {
            useLegacy = true; assetError = "This phone uses the classic speech engine"; return
        }
        let t = Self.transcriber()
        do {
            try? await AssetInventory.reserve(locale: locale)
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [t]) {
                try await request.downloadAndInstall()
            }
            assetError = nil
            analyzerReady = true
        } catch {
            assetError = error.localizedDescription
            useLegacy = true
        }
    }

    /// The part of the live words that already reads as a finished item: it ends in a time ("7 to 9 am"), or in
    /// "and then" / "next" / "after that", or has a comma followed by at least three more words. Nil when nothing new is ready.
    static func early(_ live: String, after given: String) -> String? {
        let rest = live.hasPrefix(given) ? String(live.dropFirst(given.count)) : live
        let lower = rest.lowercased()
        let patterns = [
            "^(.{6,}?\\b\\d{1,2}(?::\\d{2})?\\s?(?:am|pm|a\\.m\\.|p\\.m\\.|o'clock))\\s+(?=\\w{3,})",
            "^(.{8,}?)\\s+(?:and then|after that|next|then)\\s+(?=\\w)",
            "^(.{10,}?[^,]{3,}),\\s+(?=\\S+\\s+\\S+\\s+\\S+)",
        ]
        for p in patterns {
            if let r = lower.range(of: p, options: .regularExpression) {
                let m = try? NSRegularExpression(pattern: p).firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower))
                guard let m, m.numberOfRanges > 1, let g = Range(m.range(at: 1), in: lower) else { continue }
                _ = r
                let cut = String(rest[g]).trimmingCharacters(in: .whitespaces)
                if cut.split(separator: " ").count >= 2 { return (given + (given.isEmpty ? "" : " ") + cut).trimmingCharacters(in: .whitespaces) }
            }
        }
        return nil
    }

    /// Apple stops the app outright when one of these is used for a second talk, so every talk gets its own.
    private static func transcriber() -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: "en-US"), transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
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
            let mine = talk
            // The last talk may still be putting its engine away, so a refusal is tried once more a moment later.
            for go in 0..<2 {
                do { try await startAnalyzer(); analyzerRefused = 0; return }
                catch {
                    guard mine == talk else { return }
                    shut()
                    assetError = error.localizedDescription
                    if go == 0 { try? await Task.sleep(for: .milliseconds(250)); guard mine == talk else { return } }
                }
            }
            // Refused twice: the older engine takes this talk, and every talk once it has happened three times.
            analyzerRefused += 1
            classicNow = true
            if analyzerRefused >= 3 { useLegacy = true }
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
        guard analyzerReady else { throw EngineError("Speech not ready") }
        let mine = talk
        volatileText = ""; earlyGiven = ""
        let t = Self.transcriber()
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw EngineError("Speech has no audio format") }
        guard mine == talk else { throw CancellationError() }
        let a = SpeechAnalyzer(modules: [t])
        let (sequence, builder) = AsyncStream<AnalyzerInput>.makeStream()
        analyzer = a
        inputBuilder = builder

        resultsTask = Task { [weak self] in
            do {
                for try await result in t.results {
                    let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let self, mine == self.talk else { return }
                    if result.isFinal {
                        // What was handed over early is not said twice.
                        let rest = text.hasPrefix(self.earlyGiven) ? String(text.dropFirst(self.earlyGiven.count)).trimmingCharacters(in: .whitespaces) : text
                        self.earlyGiven = ""
                        self.volatileText = ""
                        self.onLive("")
                        if !rest.isEmpty { self.onSegment(rest) }
                    } else {
                        // Words that already read as finished go to the brain now, rather than after Apple's own pause.
                        if let cut = Self.early(text, after: self.earlyGiven) {
                            self.earlyGiven = cut
                            self.onSegment(cut)
                            self.volatileText = String(text.dropFirst(cut.count)).trimmingCharacters(in: .whitespaces)
                            self.onLive(self.volatileText)
                        } else {
                            self.volatileText = text.hasPrefix(self.earlyGiven) ? String(text.dropFirst(self.earlyGiven.count)).trimmingCharacters(in: .whitespaces) : text
                            self.onLive(self.volatileText)
                        }
                    }
                }
            } catch {
                // It gave up while the mic was on: say so, rather than listen to nobody.
                if let self, mine == self.talk, self.analyzer === a, self.inputBuilder != nil { self.onFail(error.localizedDescription) }
            }
        }

        if let clip = clipFile {
            try await a.start(inputSequence: sequence)
            playClip(clip, as: format) { builder.yield(AnalyzerInput(buffer: $0)) }
            return
        }
        let m = Microphone(as: format) { builder.yield(AnalyzerInput(buffer: $0)) }
        mic = m
        try m.open()
        try await a.start(inputSequence: sequence)
    }

    private func startLegacy() throws {
        guard let recognizer, recognizer.isAvailable else { throw EngineError("Speech is not available right now") }
        legacyBusted = 0
        listenLegacy(recognizer)
        if let clip = clipFile { playClip(clip, as: nil) { [feed] in feed.append($0) }; return }
        let m = Microphone(as: nil) { [feed] in feed.append($0) }
        mic = m
        try m.open()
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

    /// A new talk begins: whatever the last one left is put away.
    private func teardown() {
        talk += 1
        classicNow = false
        shut()
    }

    private func shut() {
        clipTask?.cancel(); clipTask = nil
        feed.request = nil
        mic?.close(); mic = nil
        inputBuilder?.finish(); inputBuilder = nil
        resultsTask?.cancel(); resultsTask = nil
        if let old = analyzer { analyzer = nil; Task { await old.cancelAndFinishNow() } }
        pauseTask?.cancel(); pauseTask = nil
        request?.endAudio(); request = nil
        recognition?.cancel(); recognition = nil
    }

    /// Stop capture, finish transcription, return the words not yet handed over.
    func stop() async -> String {
        let mine = talk
        clipTask?.cancel(); clipTask = nil
        feed.request = nil
        mic?.close(); mic = nil
        var rest = ""
        if useLegacy || classicNow {
            pauseTask?.cancel(); pauseTask = nil
            request?.endAudio()
            try? await Task.sleep(for: .milliseconds(350))
            guard mine == talk else { return "" }
            rest = legacyWords.dropFirst(legacyCommitted).joined(separator: " ")
            request = nil
            recognition?.cancel(); recognition = nil
        } else {
            inputBuilder?.finish(); inputBuilder = nil
            let a = analyzer, heard = resultsTask
            try? await a?.finalizeAndFinishThroughEndOfInput()
            await heard?.value
            // A new talk has begun while this one was finishing. It is not this one's to touch.
            guard mine == talk else { return "" }
            resultsTask = nil
            analyzer = nil
            rest = volatileText
            volatileText = ""
        }
        if clipFile == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        return rest.split(separator: " ").joined(separator: " ")
    }
}

/// The microphone for one talk. It is never used again after it is closed.
final class Microphone: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let target: AVAudioFormat?
    private let sink: (AVAudioPCMBuffer) -> Void
    private var conv: AVAudioConverter?
    private var tapped = false
    private var reopened = 0
    private var watch: NSObjectProtocol?

    /// `as` is the sound format wanted, or nil for whatever the microphone gives.
    init(as target: AVAudioFormat?, to sink: @escaping (AVAudioPCMBuffer) -> Void) { self.target = target; self.sink = sink }

    func open() throws {
        try run()
        // Headphones plugged in or taken off in the middle of a talk stop the engine. Start it again with the new microphone.
        watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.tapped, !self.engine.isRunning, self.reopened < 4 else { return }
            self.reopened += 1
            self.untap()
            try? self.run()
        }
    }

    private func run() throws {
        // AVAudioEngine stops the whole app on a microphone it does not like, instead of throwing. This turns that into an error.
        var failure: Error?
        let trouble = Guarded.run {
            let input = self.engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { failure = EngineError("The microphone gave no sound"); return }
            input.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in self?.heard(buffer) }
            self.tapped = true
            self.engine.prepare()
            do { try self.engine.start() } catch { failure = error }
        }
        if let trouble { throw EngineError(trouble) }
        if let failure { throw failure }
    }

    private func heard(_ buffer: AVAudioPCMBuffer) {
        VoiceLevel.hear(buffer)
        guard let target, buffer.format != target else { sink(buffer); return }
        if conv?.inputFormat != buffer.format { conv = AVAudioConverter(from: buffer.format, to: target) }
        guard let conv else { return }
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }
        var used = false
        let status = conv.convert(to: out, error: nil) { _, st in
            if used { st.pointee = .noDataNow; return nil }
            used = true; st.pointee = .haveData; return buffer
        }
        if status != .error, out.frameLength > 0 { sink(out) }
    }

    private func untap() {
        guard tapped else { return }
        tapped = false
        _ = Guarded.run { self.engine.inputNode.removeTap(onBus: 0) }
    }

    func close() {
        if let watch { NotificationCenter.default.removeObserver(watch) }
        watch = nil
        untap()
        if engine.isRunning { engine.stop() }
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
