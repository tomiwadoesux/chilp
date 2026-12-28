import SwiftUI
import UIKit
import AVFoundation

// What it looks like while somebody talks: only the line being said is large and black, the lines before it step up and
// go grey, and a short red line after the last word moves with the voice.

/// How loud the voice is now, from 0 to 1. Only the red line looks at it.
@MainActor
@Observable
final class VoiceLevel {
    static let shared = VoiceLevel()
    var now: CGFloat = 0

    nonisolated static func hear(_ b: AVAudioPCMBuffer) {
        guard let d = b.floatChannelData?[0], b.frameLength > 0 else { return }
        let n = Int(b.frameLength)
        var sum: Float = 0
        var i = 0
        while i < n { sum += d[i] * d[i]; i += 4 }
        let rms = sqrt(sum / Float(max(1, n / 4)))
        let loud = (20 * log10(max(rms, 0.00001)) + 50) / 36
        let v = CGFloat(min(1, max(0, loud)))
        Task { @MainActor in shared.now = max(v, shared.now * 0.55) }
    }
}

/// Where the next word will go. It goes grey when the phone has stopped listening.
struct Cursor: View {
    @Environment(\.accessibilityReduceMotion) private var calm
    let on: Bool
    var size: CGFloat = 32
    var line: CGFloat = 40

    var body: some View {
        let v: CGFloat = calm || !on ? 0.5 : VoiceLevel.shared.now
        let tall: CGFloat = 0.62 + v * 0.55
        Capsule()
            .fill(on ? Ink.live : Ink.hint)
            .frame(width: 3.5, height: size * 0.9)
            .scaleEffect(x: 1, y: tall)
            .animation(.linear(duration: 0.1), value: tall)
            .animation(.easeOut(duration: 0.25), value: on)
            .frame(width: 4, height: line)
            .accessibilityHidden(true)
    }
}

/// The words in lines. The newest line stays where it is, and the older ones go up above it.
struct SpokenLines: View {
    let words: [String]
    let listening: Bool
    var size: CGFloat = 32
    var line: CGFloat = 40
    /// Said before anything was heard.
    var hint = ""

    /// By age: how large, how far up, and how strong.
    static let scale: [CGFloat] = [1, 0.8, 0.66, 0.56]
    static let ink: [Color] = [Ink.text, Color(red: 119 / 255, green: 115 / 255, blue: 106 / 255), Color(red: 166 / 255, green: 161 / 255, blue: 150 / 255), Color(red: 166 / 255, green: 161 / 255, blue: 150 / 255)]
    static func rise(_ age: Int, _ line: CGFloat) -> CGFloat {
        var y: CGFloat = 0
        for a in 0..<min(age, 3) { y += line * scale[a] }
        return y
    }

    /// Which words go on which line, the first word of each.
    func starts(_ width: CGFloat) -> [Int] {
        guard !words.isEmpty else { return [0] }
        let font = UIFont(name: "Newsreader-Regular", size: size) ?? .systemFont(ofSize: size)
        var out = [0]
        var x: CGFloat = 0
        for (i, w) in words.enumerated() {
            let wide = (w as NSString).size(withAttributes: [.font: font]).width
            // Room for the red line after the last word.
            if x > 0, x + wide + 12 > width { out.append(i); x = 0 }
            x += wide + size * 0.25
        }
        return out
    }

    var body: some View {
        GeometryReader { g in
            let first = starts(g.size.width)
            ZStack(alignment: .bottomLeading) {
                ForEach(first.indices, id: \.self) { i in
                    row(i, first, age: first.count - 1 - i)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
            .animation(.timingCurve(0.22, 0.9, 0.24, 1, duration: 0.5), value: first.count)
        }
        .accessibilityElement()
        .accessibilityLabel(words.isEmpty ? (hint.isEmpty ? (listening ? "Listening" : "One moment") : hint) : words.joined(separator: " "))
    }

    private func row(_ i: Int, _ first: [Int], age: Int) -> some View {
        let end = i + 1 < first.count ? first[i + 1] : words.count
        let a = min(age, 3)
        return HStack(spacing: size * 0.25) {
            ForEach(first[i]..<max(first[i], end), id: \.self) { k in
                Text(words[k]).font(.custom("Newsreader-Regular", fixedSize: size)).tracking(-0.3).fixedSize()
                    .transition(.blurReplace)
            }
            if age == 0 { Cursor(on: listening, size: size, line: line) }
            if words.isEmpty && !hint.isEmpty {
                Text(hint).font(.custom("Newsreader-Regular", fixedSize: size)).tracking(-0.3).foregroundStyle(Ink.text.opacity(0.35)).fixedSize()
            }
        }
        .frame(height: line)
        .foregroundStyle(Self.ink[a])
        .scaleEffect(Self.scale[a], anchor: .bottomLeading)
        .offset(y: -Self.rise(a, line))
        .opacity(age > 2 ? 0 : 1)
        .animation(.easeOut(duration: 0.26), value: words.count)
    }
}

/// Talking into the New note button. The line being said stays in the middle of the screen.
struct Heard: View {
    @Environment(AppModel.self) private var model
    let on: Bool

    var words: [String] { on ? (model.spoken + [model.liveTranscript]).joined(separator: " ").split(separator: " ").map(String.init) : [] }

    var body: some View {
        GeometryReader { g in
            SpokenLines(words: words, listening: model.phase == .listening)
                .frame(height: 160)
                .offset(y: g.size.height * 0.5 - 160)
            GoesTo(words: words).padding(.top, 60)
        }
        .padding(.horizontal, 24)
        .opacity(on ? 1 : 0)
        .animation(.easeOut(duration: 0.28), value: on)
        .allowsHitTesting(false)
        .accessibilityHidden(!on)
    }
}

/// Asking Search something: the words start at the top, where the question stays once it is answered.
struct Asking: View {
    @Environment(AppModel.self) private var model
    let on: Bool

    var words: [String] { on ? (model.asked + [model.liveTranscript]).joined(separator: " ").split(separator: " ").map(String.init) : [] }

    var body: some View {
        GeometryReader { g in
            question(g.size.width - 48)
            TopBar {
                Button { model.askCancel() } label: { ChipIcon(systemName: "chevron.left") }.buttonStyle(Press(scale: 0.9)).accessibilityLabel("Stop searching").accessibilityHidden(!on)
            } trailing: { EmptyView() }
        }
        .overlay(alignment: .bottomLeading) { typeInstead.accessibilityHidden(!on) }
        .opacity(on ? 1 : 0)
        .animation(.easeOut(duration: 0.24), value: on)
        .allowsHitTesting(on)
        .accessibilityHidden(!on)
    }

    func question(_ width: CGFloat) -> some View {
        let lines = SpokenLines(words: words, listening: model.phase == .listening, size: 29, line: 38, hint: "What are you looking for?")
        let n = lines.starts(width).count
        // The top line keeps its place, so the newest one goes down as lines are added.
        return lines
            .frame(width: width, height: 38 + SpokenLines.rise(min(n - 1, 2), 38))
            .offset(x: 24, y: 53)
            .animation(.timingCurve(0.22, 0.9, 0.24, 1, duration: 0.5), value: n)
            .allowsHitTesting(false)
    }

    var typeInstead: some View {
        Button { model.askType() } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium))
                Text("Type instead").font(Face.ui(16))
                Spacer(minLength: 0)
                Image(systemName: "keyboard").font(.system(size: 15)).foregroundStyle(Ink.ink)
            }
            .foregroundStyle(Ink.soft)
            .padding(.leading, 16).padding(.trailing, 14).frame(height: 44)
            .glassEffect(.regular, in: .capsule)
        }
        .buttonStyle(Press(scale: 0.98))
        .padding(.leading, 16).padding(.trailing, 82).padding(.bottom, 16)
    }
}

/// Talking inside a note: white comes up from the bottom, with the line being said in the middle of the screen.
struct NoteHeard: View {
    @Environment(AppModel.self) private var model
    let on: Bool

    var words: [String] { on ? model.liveTranscript.split(separator: " ").map(String.init) : [] }

    var body: some View {
        GeometryReader { g in
            LinearGradient(stops: [
                .init(color: .white.opacity(0), location: 0.1), .init(color: .white.opacity(0.94), location: 0.36), .init(color: .white, location: 0.6),
            ], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            SpokenLines(words: words, listening: on)
                .frame(width: max(1, g.size.width - 48), height: 160)
                .offset(x: 24, y: g.size.height * 0.5 - 160)
        }
        .opacity(on ? 1 : 0)
        .animation(.easeOut(duration: 0.28), value: on)
        .allowsHitTesting(false)
        .accessibilityHidden(!on)
    }
}
