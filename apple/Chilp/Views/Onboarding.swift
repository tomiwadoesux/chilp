import SwiftUI
import AVFoundation

/// First run: Welcome 1, Welcome 2, Getting ready, then Microphone. Every page shares one layout.
struct Onboarding: View {
    @Environment(AppModel.self) private var model
    @AppStorage("onboarded") private var onboarded = false
    @State private var page = 0
    @State private var preparing = false
    @State private var prepared = false

    var body: some View {
        ZStack {
            Ink.paper.ignoresSafeArea()
            switch page {
            case 0:
                OnboardPage(art: "swallows", headline: "A notebook\nyou talk to.",
                            text: "Hold one button and speak. Xchilp writes it down.",
                            dot: 0, button: "Continue", icon: nil, enabled: true,
                            foot: "Setup takes a minute, once.") { page = 1 }
            case 1:
                OnboardPage(art: "philosopher", headline: "Say it once.\nIt is written.",
                            text: "Lists, notes and poems land where they belong. Say “delete that” to take it back.",
                            dot: 1, button: "Continue", icon: nil, enabled: true,
                            foot: "Next, Xchilp gets speech ready.") { page = 2 }
            case 2:
                OnboardPage(art: "satellite", headline: "Getting ready",
                            text: prepared ? "Speech is set up on this iPhone." : "Setting up speech on this iPhone. This only happens once.",
                            dot: 2, button: "Continue", icon: nil, enabled: prepared, progress: !prepared,
                            foot: "Keep Xchilp open while this finishes.") { page = 3 }
                    .task {
                        guard !preparing else { return }
                        preparing = true
                        await model.speech.prepareAssets()
                        withAnimation { prepared = true }
                    }
            default:
                OnboardPage(art: "temple", headline: "It listens only\nwhen you ask.",
                            text: "Hold the button and let go when you are done, or tap to start and tap to stop. What you say in between becomes your notes.",
                            dot: nil, button: "Allow microphone", icon: "mic.fill", enabled: true,
                            foot: "Your iPhone will ask you to confirm.") {
                    Task {
                        _ = await AVAudioApplication.requestRecordPermission()
                        onboarded = true
                    }
                }
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.1), value: page)
        .sensoryFeedback(.selection, trigger: page)
    }
}

struct OnboardPage: View {
    let art: String
    let headline: String
    let text: String
    let dot: Int?
    let button: String
    let icon: String?
    let enabled: Bool
    var progress = false
    let foot: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 7) {
                LogoMark(size: 34)
                Text("Xchilp").font(Face.serif(19, bold: true)).foregroundStyle(Ink.ink)
            }
            .padding(.top, 6)
            Image(art).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .accessibilityHidden(true)
            Text(headline).font(Face.serif(38, bold: true)).foregroundStyle(Ink.text)
                .multilineTextAlignment(.center).lineSpacing(-2)
            Text(text).font(Face.ui(16)).foregroundStyle(Ink.soft)
                .multilineTextAlignment(.center).lineSpacing(4)
                .frame(maxWidth: 300).padding(.top, 12).padding(.bottom, 22)
            if progress {
                ProgressView().progressViewStyle(.linear).tint(Ink.ink).frame(width: 220).padding(.bottom, 22)
            } else if let dot {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule().fill(i == dot ? Ink.ink : Ink.ink.opacity(0.2)).frame(width: i == dot ? 20 : 6, height: 6)
                    }
                }
                .padding(.bottom, 22)
            }
            Button(action: action) {
                HStack(spacing: 8) {
                    if let icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
                    Text(button).font(Face.ui(16, .semibold))
                    if icon == nil { Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)) }
                }
                .foregroundStyle(Ink.paper)
                .padding(.horizontal, 38).frame(height: 54)
                .background(Ink.ink.opacity(enabled ? 1 : 0.35), in: Capsule())
            }
            .buttonStyle(Press())
            .disabled(!enabled)
            Text(foot).font(Face.ui(12.5)).foregroundStyle(Ink.soft).padding(.top, 14).padding(.bottom, 18)
        }
        .padding(.horizontal, 30)
        .transition(.blurReplace)
        .id(headline)
    }
}
