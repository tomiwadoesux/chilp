import SwiftUI
import UIKit
import CoreImage

extension Animation {
    /// How Settings glides in and out when it is not under a finger.
    static let side = Animation.spring(duration: 0.46, bounce: 0)
}

/// Settings comes in from the left and follows the finger. The page behind stays where it is, shrinks a little and
/// blurs, most on the left, while the paper slides over it. Drag from the left edge, or tap the gear.
struct SettingsSide: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var calm
    @Binding var p: CGFloat
    @State private var wide: CGFloat = 393
    /// Where it was when the finger came down; nil while nobody drags.
    @State private var from: CGFloat?

    var atHome: Bool { model.path.isEmpty && model.compose == .idle && !model.editing }

    func body(content: Content) -> some View {
        ZStack(alignment: .leading) {
            ZStack {
                content
                    .allowsHitTesting(p == 0)
                    .accessibilityHidden(p > 0)
                SideBlur(p: p).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            }
            .scaleEffect(calm ? 1 : 1 - 0.025 * p, anchor: .trailing)

            if atHome && p == 0 {
                // A narrow strip along the edge catches the drag. Nothing under it can be tapped anyway.
                Color.clear.frame(width: 16).contentShape(Rectangle()).gesture(drag).accessibilityHidden(true)
            }
            if p > 0 || from != nil {
                LinearGradient(stops: [
                    .init(color: Ink.paper, location: 0), .init(color: Ink.paper, location: 0.66), .init(color: Ink.paper.opacity(0.86), location: 0.74),
                    .init(color: Ink.paper.opacity(0.5), location: 0.87), .init(color: Ink.paper.opacity(0), location: 1),
                ], startPoint: .leading, endPoint: .trailing)
                    .frame(width: wide * 1.5)
                    .scaleEffect(x: max(0.001, p), anchor: .leading)
                    .opacity(min(1, p * 2.5))
                    .frame(width: wide, alignment: .leading)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                SettingsPage { withAnimation(.side) { p = 0 } }
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .black, location: min(1, max(0, p * 1.7 - 0.6))),
                            .init(color: .clear, location: min(1.0001, max(0.0001, p * 1.7 - 0.12))),
                        ], startPoint: .leading, endPoint: .trailing)
                        .opacity(p >= 1 ? 0 : 1)
                        .overlay { if p >= 1 { Color.black } }
                        .ignoresSafeArea()
                    }
                    .opacity(max(0, p * 1.7 - 0.7))
                    .offset(x: calm ? 0 : (p - 1) * 84)
                    .simultaneousGesture(drag)
                    .accessibilityAddTraits(.isModal)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = max(1, $0) }
    }

    var drag: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { v in
                // Up and down belongs to the list.
                if from == nil {
                    guard abs(v.translation.width) > abs(v.translation.height) * 1.3 else { return }
                    from = p
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                p = min(1, max(0.002, (from ?? 0) + v.translation.width / wide))
            }
            .onEnded { v in
                guard from != nil else { return }
                from = nil
                let speed = v.velocity.width
                let open = abs(speed) > 220 ? speed > 0 : p > 0.5
                withAnimation(.side) { p = open ? 1 : 0 }
            }
    }
}

/// A picture of the page, blurred three ways and laid over it. Each layer is cut to a soft edge that moves with `p`,
/// so the blur is strongest on the left and runs out ahead of the paper.
struct SideBlur: UIViewRepresentable, Animatable {
    var p: CGFloat
    var animatableData: CGFloat { get { p } set { p = newValue } }
    func makeUIView(context: Context) -> SideBlurView { SideBlurView() }
    func updateUIView(_ v: SideBlurView, context: Context) { v.set(p) }
}

final class SideBlurView: UIView {
    private var layers: [CALayer] = [], cuts: [CAGradientLayer] = []
    private var shown: CGFloat = 0
    private var shot = 0
    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let sigma: [Double] = [3, 7, 14]
    /// Where each layer is still whole, and where it has gone, as shares of the width when fully in.
    private static let reach: [(CGFloat, CGFloat)] = [(1.0, 1.4), (0.74, 1.05), (0.5, 0.82)]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        for _ in Self.sigma {
            let l = CALayer(), m = CAGradientLayer()
            m.colors = [UIColor.black.cgColor, UIColor.clear.cgColor]
            m.startPoint = CGPoint(x: 0, y: 0.5); m.endPoint = CGPoint(x: 1, y: 0.5)
            l.mask = m
            layer.addSublayer(l); layers.append(l); cuts.append(m)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ p: CGFloat) {
        if p > 0 && shown == 0 { takePicture() }
        shown = p
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if p == 0 {
            isHidden = true; shot += 1
            for l in layers { l.contents = nil }
        } else {
            isHidden = false
            for (i, m) in cuts.enumerated() {
                let (a, b) = Self.reach[i]
                let end = max(1, bounds.width * b * p)
                layers[i].frame = bounds
                m.frame = CGRect(x: 0, y: 0, width: end, height: bounds.height)
                m.locations = [NSNumber(value: Double(a / b)), 1]
            }
        }
        CATransaction.commit()
    }

    private func takePicture() {
        guard let window, bounds.width > 0 else { return }
        shot += 1
        let mine = shot
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let area = convert(bounds, to: window)
        let image = UIGraphicsImageRenderer(size: bounds.size, format: f).image { _ in
            window.drawHierarchy(in: CGRect(x: -area.minX, y: -area.minY, width: window.bounds.width, height: window.bounds.height), afterScreenUpdates: false)
        }
        guard let cg = image.cgImage else { return }
        DispatchQueue.global(qos: .userInteractive).async {
            let src = CIImage(cgImage: cg)
            for (i, s) in Self.sigma.enumerated() {
                let b = src.clampedToExtent().applyingGaussianBlur(sigma: s).cropped(to: src.extent)
                guard let out = Self.context.createCGImage(b, from: src.extent) else { continue }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.shot == mine, !self.isHidden else { return }
                    CATransaction.begin(); CATransaction.setDisableActions(true)
                    self.layers[i].contents = out
                    CATransaction.commit()
                }
            }
        }
    }
}

/// What a row in Settings leads to.
enum SettingRow: String, CaseIterable, Identifiable {
    case speech, language, talk, say, place, lists, size, buzz, privacy, export, help, delete
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .speech: return "mic"
        case .language: return "globe"
        case .talk: return "circle.circle"
        case .say: return "text.bubble"
        case .place: return "stack"
        case .lists: return "checklist"
        case .size: return "textformat.size"
        case .buzz: return "iphone.radiowaves.left.and.right"
        case .privacy: return "checkmark.shield"
        case .export: return "square.and.arrow.up"
        case .help: return "questionmark.circle"
        case .delete: return "trash"
        }
    }
    var title: String {
        switch self {
        case .speech: return "Speech"
        case .language: return "Language"
        case .talk: return "Talk button"
        case .say: return "What you can say"
        case .place: return "New notes go to"
        case .lists: return "Lists"
        case .size: return "Text size"
        case .buzz: return "Vibration"
        case .privacy: return "Privacy"
        case .export: return "Export notes"
        case .help: return "Help"
        case .delete: return "Delete all notes"
        }
    }
    /// The line under the title on its own page. Search looks here too.
    var about: String {
        switch self {
        case .speech: return "Where your words are turned into text."
        case .language: return "The language it listens for."
        case .talk: return "How the round button starts listening."
        case .say: return "Tap or hold the button and talk. No menus to learn."
        case .place: return "When you don’t say where a note belongs."
        case .lists: return "The order things are kept in."
        case .size: return "How big your notes are to read."
        case .buzz: return "A short tap when recording starts."
        case .privacy: return "What is kept, and where."
        case .export: return "Every note as plain text."
        case .help: return "If something goes wrong."
        case .delete: return ""
        }
    }
}

/// The choices kept from Settings. Plain defaults, read where they are needed.
enum Prefs {
    static let talk = "talkButton", place = "newNotesGoTo", lists = "sortLists", size = "noteTextSize", buzz = "buzz"
    static var both: Bool { mode == 0 }
    /// 0 hold or tap, 1 hold only, 2 tap only.
    static var mode: Int { UserDefaults.standard.integer(forKey: talk) }
    static var home: String { UserDefaults.standard.string(forKey: place) ?? "Inbox" }
    static var sorted: Bool { UserDefaults.standard.bool(forKey: lists) }
    static var buzzes: Bool { UserDefaults.standard.object(forKey: buzz) as? Bool ?? true }
    static let sizes: [(String, Double)] = [("Small", 0.88), ("Default", 1), ("Large", 1.15), ("Larger", 1.32)]
}

/// Plain rows on the paper: an outline icon, the name, what it is set to now, and an arrow.
struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    @AppStorage(Prefs.talk) private var talk = 0
    @AppStorage(Prefs.place) private var place = "Inbox"
    @AppStorage(Prefs.lists) private var lists = false
    @AppStorage(Prefs.size) private var size = 1.0
    @AppStorage(Prefs.buzz) private var buzz = true
    @State private var find = ""
    @State private var open: SettingRow?
    /// Stays behind while the page slides out, so its words do not vanish first.
    @State private var last: SettingRow = .speech
    @State private var confirmDelete = false
    @FocusState private var finding: Bool

    var rows: [SettingRow] {
        let q = find.trimmingCharacters(in: .whitespaces).lowercased()
        return SettingRow.allCases.filter { q.isEmpty || $0.title.lowercased().contains(q) || $0.about.lowercased().contains(q) }
    }

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .top) {
                list
                    .offset(x: open == nil ? 0 : -g.size.width * 0.26)
                    .opacity(open == nil ? 1 : 0)
                    .allowsHitTesting(open == nil)
                    .accessibilityHidden(open != nil)
                page(last)
                    .offset(x: open == nil ? g.size.width * 0.6 : 0)
                    .opacity(open == nil ? 0 : 1)
                    .allowsHitTesting(open != nil)
                    .accessibilityHidden(open == nil)
            }
        }
        .alert("Delete every note?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete all", role: .destructive) { model.deleteAll(); close() }
        } message: { Text("This removes all notes from this phone. You can’t undo this.") }
    }

    var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(rows) { r in
                    if r == .export {
                        ShareLink(item: model.exportText) { line(r) }.buttonStyle(SettingPress())
                    } else {
                        Button { tap(r) } label: { line(r) }.buttonStyle(SettingPress())
                    }
                }
                if rows.isEmpty {
                    Text("Nothing called that.").font(Face.ui(15)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
                }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .softTop {
            HStack(spacing: 10) {
                Button { finding = false; close() } label: { ChipIcon(systemName: "chevron.left") }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Close settings")
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.hint)
                    TextField("", text: $find, prompt: Text("Search settings").foregroundStyle(Ink.hint))
                        .font(Face.ui(16)).foregroundStyle(Ink.text).focused($finding).autocorrectionDisabled().submitLabel(.done)
                        .accessibilityLabel("Search settings")
                    if !find.isEmpty {
                        Button { find = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(Ink.hint) }
                            .buttonStyle(.plain).accessibilityLabel("Clear")
                    }
                }
                .padding(.horizontal, 14).frame(height: 36)
                .background(Ink.field, in: Capsule())
            }
            .padding(.horizontal, 16)
        }
    }

    func line(_ r: SettingRow) -> some View {
        let tint = r == .delete ? Ink.live : Ink.text
        return HStack(spacing: 16) {
            Group {
                if r.icon == "stack" { StackIcon(size: 24, line: 1.8) } else { Image(systemName: r.icon).font(.system(size: 20, weight: .regular)) }
            }
            .frame(width: 26, height: 26)
            Text(r.title).font(Face.ui(17, .medium))
            Spacer(minLength: 8)
            Text(value(r)).font(Face.ui(15)).foregroundStyle(Ink.soft).lineLimit(1)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.hint).padding(.leading, -6)
        }
        .foregroundStyle(tint)
        .frame(height: 56)
        .contentShape(Rectangle())
    }

    func value(_ r: SettingRow) -> String {
        switch r {
        case .speech: return "On this phone"
        case .language: return "English"
        case .talk: return ["Hold or tap", "Hold", "Tap"][min(2, max(0, talk))]
        case .place: return place
        case .lists: return lists ? "Sorted" : "As spoken"
        case .size: return Prefs.sizes.first { abs($0.1 - size) < 0.01 }?.0 ?? "Default"
        case .buzz: return buzz ? "On" : "Off"
        default: return ""
        }
    }

    func tap(_ r: SettingRow) {
        finding = false
        if r == .delete { confirmDelete = true; return }
        last = r
        withAnimation(.house) { open = r }
    }

    // MARK: the page behind a row

    func page(_ r: SettingRow) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(r.title).font(Face.serif(28, bold: true)).foregroundStyle(Ink.text)
                Text(r.about).font(Face.ui(15)).foregroundStyle(Ink.soft).padding(.top, 4).padding(.bottom, 14)
                choices(r)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .softTop {
            HStack {
                Button { withAnimation(.house) { open = nil } } label: { ChipIcon(systemName: "chevron.left") }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back to settings")
                Spacer()
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder func choices(_ r: SettingRow) -> some View {
        switch r {
        case .talk: ForEach(Array(["Hold or tap", "Hold only", "Tap only"].enumerated()), id: \.offset) { i, t in pick(t, talk == i) { talk = i } }
        case .place: ForEach(model.folders, id: \.name) { f in pick(f.name, place == f.name) { place = f.name } }
        case .lists:
            pick("As spoken", !lists) { lists = false }
            pick("Sorted for me", lists) { lists = true }
        case .size: ForEach(Prefs.sizes, id: \.0) { n, v in pick(n, abs(size - v) < 0.01, font: Face.serif(19 * v)) { size = v } }
        case .buzz:
            pick("On", buzz) { buzz = true }
            pick("Off", !buzz) { buzz = false }
        case .language: pick("English", true) {}; quiet("More languages come later.")
        case .speech:
            fact("Turning speech into text", model.phase == .booting ? "Getting ready" : "Ready")
            fact("Understanding what you want", model.modelStatus)
        case .say: ForEach(Self.sayings, id: \.0) { a, b in saying(a, b) }
        case .privacy:
            para("Your notes are kept on this phone.")
            para("The sound of your voice is never saved. Only the words are.")
            para("If this phone can’t read speech by itself, the sound is sent to Apple to be read, and the words come back.")
        case .help:
            para("Tell us what you did and what happened. The log helps: it holds what you said and what Xchilp did with it.")
            ShareLink(item: model.logText().isEmpty ? "No sessions logged yet." : model.logText()) {
                Text("Share the log").font(Face.ui(17, .medium)).foregroundStyle(Ink.ink).frame(height: 52).contentShape(Rectangle())
            }
            .buttonStyle(SettingPress())
            if !model.lastCrash.isEmpty { fact("Last run stopped at", model.lastCrash) }
        default: EmptyView()
        }
    }

    static let sayings: [(String, String)] = [
        ("Start a list", "“Milk, eggs and bread”"), ("Tick something", "“Tick the milk”"), ("Take it back", "“Undo that”"),
        ("Remove something", "“Delete the eggs”"), ("New paragraph", "“New paragraph”"), ("Start a poem", "“New poem called rain”"),
        ("Open something", "“Open call notes”"), ("Go somewhere", "“Go home”"), ("Find something", "“Search for the landlord”"),
        ("Move a note", "“Move this to Journal”"), ("Pin a note", "“Pin this”"), ("Make a stack", "“New stack recipes”"),
    ]

    func pick(_ t: String, _ on: Bool, font: Font = Face.ui(17, .medium), _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeOut(duration: 0.16)) { run() } } label: {
            HStack {
                Text(t).font(font).foregroundStyle(Ink.text)
                Spacer()
                Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.ink).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.6)
            }
            .frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(SettingPress())
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    func quiet(_ t: String) -> some View { Text(t).font(Face.ui(15)).foregroundStyle(Ink.soft).padding(.top, 8) }
    func para(_ t: String) -> some View { Text(t).font(Face.serif(19)).lineSpacing(5).foregroundStyle(Ink.text).padding(.bottom, 18) }
    func fact(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(Face.ui(17, .medium)).foregroundStyle(Ink.text)
            Text(v).font(Face.ui(15)).foregroundStyle(Ink.soft)
        }
        .padding(.vertical, 9)
    }
    func saying(_ t: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(t).font(Face.ui(16, .medium)).foregroundStyle(Ink.text).frame(width: 140, alignment: .leading)
            Text(v).font(Face.serif(17)).foregroundStyle(Ink.soft)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
    }
}

/// A row answers by fading and dipping a little under the finger.
struct SettingPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.06) : .spring(duration: 0.3, bounce: 0.2), value: configuration.isPressed)
    }
}
