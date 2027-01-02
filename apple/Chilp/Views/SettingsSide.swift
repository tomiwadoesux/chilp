import SwiftUI
import UIKit
import CoreImage
import UniformTypeIdentifiers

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

            if atHome && (p == 0 || from != nil) {
                // A narrow strip along the edge catches the drag, and stays for as long as the finger does. Nothing under it can be tapped anyway.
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
                    guard !SizePage.holding, !SizePage.up, abs(v.translation.width) > abs(v.translation.height) * 1.3 else { return }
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
    case examples, speech, language, talk, say, place, lists, size, buzz, privacy, export, help, delete
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .examples: return "square.stack.3d.up"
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
        case .examples: return "Example notes"
        case .speech: return "Speech"
        case .language: return "Language"
        case .talk: return "Talk button"
        case .say: return "What you can say"
        case .place: return "New notes go to"
        case .lists: return "Lists"
        case .size: return "Text size"
        case .buzz: return "Haptics"
        case .privacy: return "Privacy"
        case .export: return "Export notes"
        case .help: return "Help"
        case .delete: return "Delete all notes"
        }
    }
    /// Other words somebody may search for.
    var about: String {
        switch self {
        case .examples: return "sample dummy made up notes fill clear"
        case .speech: return "on this phone voice recogniser"
        case .language: return "english"
        case .talk: return "hold tap listen record"
        case .say: return "commands voice words"
        case .place: return "stack inbox"
        case .lists: return "sorted order as spoken"
        case .size: return "small large bigger font"
        case .buzz: return "vibration taps feel"
        case .privacy: return "saved voice sound"
        case .export: return "text file zip share"
        case .help: return "problem log support"
        case .delete: return "remove erase"
        }
    }
}

/// The choices kept from Settings. Plain defaults, read where they are needed.
enum Prefs {
    static let talk = "talkButton", place = "newNotesGoTo", lists = "sortLists", size = "noteTextSize", buzz = "buzz", write = "buzzWritten", tick = "buzzTick"
    static var both: Bool { mode == 0 }
    /// 0 hold or tap, 1 hold only, 2 tap only.
    static var mode: Int { UserDefaults.standard.integer(forKey: talk) }
    /// Where a note said from Home goes. Empty: on its own, in no stack.
    static var home: String { UserDefaults.standard.string(forKey: place) ?? "" }
    static var sorted: Bool { UserDefaults.standard.bool(forKey: lists) }
    static var buzzes: Bool { UserDefaults.standard.object(forKey: buzz) as? Bool ?? true }
    /// A soft tap as words land, and a light one when an item is ticked.
    static var written: Bool { UserDefaults.standard.object(forKey: write) as? Bool ?? true }
    static var ticks: Bool { UserDefaults.standard.bool(forKey: tick) }
    /// The five sizes a note can be read at, as a share of the usual 19.
    static let sizes: [(String, Double)] = [("Small", 16.5 / 19), ("Default", 1), ("Large", 21.5 / 19), ("Larger", 24.5 / 19), ("Largest", 28.0 / 19)]
    static func sizeAt(_ v: Double) -> Int { sizes.indices.min { abs(sizes[$0].1 - v) < abs(sizes[$1].1 - v) } ?? 1 }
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
    @AppStorage(Prefs.write) private var written = true
    @AppStorage(Prefs.tick) private var ticks = false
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
                    Button { tap(r) } label: { line(r) }.buttonStyle(SettingPress())
                }
                if rows.isEmpty {
                    Text("Nothing called that.").font(Face.ui(15)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
                }
                if find.isEmpty {
                    Text("© 2026 Xchilp").font(Face.ui(11)).foregroundStyle(Ink.hint).padding(.top, 62)
                }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
            .background { NoBounce() }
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
        case .examples: return model.hasMonths ? "On" : "Off"
        case .speech: return "On this phone"
        case .language: return "English"
        case .talk: return ["Hold or tap", "Hold", "Tap"][min(2, max(0, talk))]
        case .place: return place.isEmpty ? "On their own" : place
        case .lists: return lists ? "Sorted" : "As spoken"
        case .size: return Prefs.sizes[Prefs.sizeAt(size)].0
        case .buzz: return buzz || written || ticks ? "On" : "Off"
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

    /// A small title in line with the back arrow, and everything under it on one left edge.
    func page(_ r: SettingRow) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { choices(r) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 24)
                .background { NoBounce() }
        }
        .scrollIndicators(.hidden)
        .softTop {
            HStack {
                Button { withAnimation(.house) { open = nil } } label: { ChipIcon(systemName: "chevron.left") }
                    .buttonStyle(Press(scale: 0.9)).accessibilityLabel("Back to settings")
                Spacer()
            }
            .overlay { Text(r.title).font(Face.ui(16, .semibold)).foregroundStyle(Ink.text).lineLimit(1).padding(.horizontal, 54).accessibilityAddTraits(.isHeader) }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder func choices(_ r: SettingRow) -> some View {
        switch r {
        case .talk:
            pick("Hold or tap", "Hold and let go, or tap to start and stop.", talk == 0) { talk = 0 }
            pick("Hold only", "It listens only while your finger is down.", talk == 1) { talk = 1 }
            pick("Tap only", "Tap to start, tap again to stop.", talk == 2, last: true) { talk = 2 }
        case .place:
            let all = model.folders
            pick("On their own", "In Recent notes, in no stack. You can move them later.", place.isEmpty) { place = "" }
            ForEach(all, id: \.name) { f in pick(f.name, "", place == f.name, side: "\(f.count) note\(f.count == 1 ? "" : "s")", last: f.name == all.last?.name) { place = f.name } }
        case .lists:
            pick("As spoken", "Exactly the order you said them in.", !lists) { lists = false }
            pick("Sorted for me", "Grouped by kind. The rest goes under Others.", lists, last: true) { lists = true }
        case .size: SizePage(size: $size)
        case .examples:
            Toggle(isOn: Binding(get: { model.hasMonths }, set: { on in withAnimation(.house) { if on { model.fillMonths() } else { model.clearMonths() } } })) {
                words("Show example notes", "Seven months of made-up notes, so you can see the app full. Your own notes are never touched.")
            }
            .tint(Ink.ink).padding(.vertical, 10).frame(minHeight: 60)
            .sensoryFeedback(.success, trigger: model.hasMonths)
        case .buzz:
            flip("When recording starts", "One firm tap, so you know it heard you.", $buzz)
            flip("When something is written", "A soft tap as the words land.", $written)
            flip("When you tick an item", "A light click.", $ticks, last: true)
        case .language:
            pick("English", "", true, last: true) {}
            Text("More languages come later.").font(Face.ui(15)).foregroundStyle(Ink.soft).padding(.top, 14)
        case .speech:
            fact("mic", "Turning speech into text", model.phase == .booting ? "Getting ready." : "Ready on this phone.")
            fact("text.badge.checkmark", "Understanding what you want", "In Xchilp’s cloud. Without a connection, this phone does what it can.")
        case .say:
            ForEach(Self.sayings, id: \.0) { a, b in saying(a, b, last: a == Self.sayings.last?.0) }
        case .privacy:
            fact("stack", "Your notes", "They are saved on this phone.")
            fact("mic", "Your voice", "The sound is never saved. Only the words are.")
            fact("cloud", "When this phone can’t do it", "If it can’t read speech by itself, the sound is sent to Apple to be written down, and the words come back.")
            fact("sparkles", "What you ask for", "What you say is sent to Xchilp’s cloud to be understood. The note you are in and the names of your notes and stacks go with it, so that it knows what you mean.")
            fact("text.cursor", "Titles", model.intent.onPhone ? "This phone makes them by itself." : "The words of a note are sent to Xchilp’s cloud when it needs a title.")
        case .export:
            ShareLink(item: ExportText(text: model.exportText), preview: SharePreview("Xchilp notes")) { fact("doc.text", "One text file", "Every note, one after another.") }.buttonStyle(SettingPress())
            ShareLink(item: ExportZip(files: model.exportFiles), preview: SharePreview("Xchilp notes")) { fact("archivebox", "A file for each note", "In a zip, sorted by stack.") }.buttonStyle(SettingPress())
        case .help:
            ShareLink(item: model.logText().isEmpty ? "No sessions logged yet." : model.logText()) {
                fact("exclamationmark.triangle", "Report a problem", "Share the log: what you said, and what Xchilp did with it. You choose where it goes.")
            }
            .buttonStyle(SettingPress())
            if !model.lastCrash.isEmpty { fact("bolt", "Last run stopped at", model.lastCrash) }
        case .delete: EmptyView()
        }
    }

    static let sayings: [(String, String)] = [
        ("Start a list", "“Milk, eggs and bread”"), ("Tick something", "“Tick the milk”"), ("Take it back", "“Undo that”"),
        ("Remove something", "“Delete the eggs”"), ("New paragraph", "“New paragraph”"), ("Start a poem", "“New poem called rain”"),
        ("Open something", "“Open call notes”"), ("Go somewhere", "“Go home”"), ("Find something", "“Search for the landlord”"),
        ("Move a note", "“Move this to Journal”"), ("Pin a note", "“Pin this”"), ("Make a stack", "“New stack recipes”"),
        ("Put it in a case", "“Put Journal in the church case”"), ("Give a heading", "“New heading, food”"), ("Make a table", "“Put these in a table”"), ("Add to another note", "“In my Kendrick notes, add…”"),
    ]

    func words(_ t: String, _ d: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(Face.ui(17, .medium)).foregroundStyle(Ink.text)
            if !d.isEmpty { Text(d).font(Face.ui(14)).foregroundStyle(Ink.soft).multilineTextAlignment(.leading) }
        }
    }

    func pick(_ t: String, _ d: String, _ on: Bool, side: String = "", last: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(duration: 0.24, bounce: 0.35)) { run() } } label: {
            HStack(spacing: 16) {
                words(t, d)
                Spacer(minLength: 0)
                if !side.isEmpty { Text(side).font(Face.ui(15)).foregroundStyle(Ink.soft).monospacedDigit() }
                Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Ink.ink).opacity(on ? 1 : 0).scaleEffect(on ? 1 : 0.6)
            }
            .padding(.vertical, 10).frame(minHeight: 60)
            .overlay(alignment: .bottom) { if !last { Rectangle().fill(Ink.line).frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingPress())
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityLabel(t)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    func flip(_ t: String, _ d: String, _ on: Binding<Bool>, last: Bool = false) -> some View {
        Toggle(isOn: on) { words(t, d) }
            .tint(Ink.ink)
            .padding(.vertical, 10).frame(minHeight: 60)
            .overlay(alignment: .bottom) { if !last { Rectangle().fill(Ink.line).frame(height: 1) } }
            .sensoryFeedback(.selection, trigger: on.wrappedValue)
    }

    func fact(_ icon: String, _ t: String, _ d: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Group { if icon == "stack" { StackIcon(size: 24, line: 1.8) } else { Image(systemName: icon).font(.system(size: 19)) } }
                .foregroundStyle(Ink.text).frame(width: 26, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(t).font(Face.ui(17, .medium)).foregroundStyle(Ink.text)
                Text(d).font(Face.ui(15)).lineSpacing(2).foregroundStyle(Ink.soft).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    func saying(_ t: String, _ v: String, last: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(t).font(Face.ui(15, .medium)).foregroundStyle(Ink.text).frame(width: 132, alignment: .leading)
            Text(v).font(Face.serif(17)).foregroundStyle(Ink.soft)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(Ink.line).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }
}

/// A piece of a real note, and under it five steps to slide between. The note changes as the finger passes each one.
struct SizePage: View {
    /// A finger is on the slider, so the drag is not one that closes Settings.
    @MainActor static var holding = false
    /// While this page is up a drag to the left is for the slider, and never closes Settings. The arrow does.
    @MainActor static var up = false
    @Binding var size: Double
    /// Where the knob is while a finger holds it, from 0 to 4.
    @State private var held: CGFloat?

    var body: some View {
        let at = Prefs.sizeAt(size)
        let px = 19 * Prefs.sizes[at].1
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: px * 0.35) {
                Text("Call notes").font(.custom("Newsreader-SemiBold", fixedSize: px * 1.36))
                Text("Supplier wants the deposit by Friday. Ask about the second batch, and whether delivery covers Ibadan or stops at the depot.")
                    .font(.custom("Newsreader-Regular", fixedSize: px)).lineSpacing(px * 0.18)
            }
            .foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: 236, alignment: .topLeading)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.rule).frame(height: 1) }
            // Each step is simply there. Letters on their way to a new line would run over each other.
            .transaction { $0.animation = nil }

            HStack(spacing: 2) {
                Text("A").font(.custom("Newsreader-Regular", fixedSize: 17)).frame(width: 14)
                GeometryReader { g in
                    let run = g.size.width - 44, x = 22 + run * (held ?? CGFloat(at)) / 4
                    ZStack(alignment: .leading) {
                        Capsule().fill(Ink.rule).frame(width: run, height: 2).offset(x: 22)
                        Capsule().fill(Ink.ink).frame(width: max(0, x - 22), height: 2).offset(x: 22)
                        ForEach(0..<5, id: \.self) { i in Circle().fill(i < at ? Ink.ink : Ink.box).frame(width: 6, height: 6).offset(x: 19 + run * CGFloat(i) / 4) }
                        Circle().fill(Ink.card).frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(Ink.text.opacity(0.1), lineWidth: 0.5))
                            .shadow(color: Ink.text.opacity(0.16), radius: 3, y: 2)
                            .scaleEffect(held == nil ? 1 : 1.15)
                            .offset(x: x - 13)
                    }
                    // As wide as the whole line, or the knob cannot be picked up again at its right end.
                    .frame(width: g.size.width, height: 44, alignment: .leading)
                    .animation(held == nil ? .spring(duration: 0.28, bounce: 0.15) : nil, value: at)
                    .animation(.spring(duration: 0.2), value: held == nil)
                    .contentShape(Rectangle())
                    // Ahead of the drag that closes Settings.
                    .highPriorityGesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            Self.holding = true
                            let t = min(4, max(0, (v.location.x - 22) / run * 4))
                            held = t
                            size = Prefs.sizes[Int(t.rounded())].1
                        }
                        .onEnded { _ in
                            Self.holding = false
                            withAnimation(.spring(duration: 0.28, bounce: 0.15)) { held = nil }
                        })
                }
                .frame(height: 44)
                Text("A").font(.custom("Newsreader-Regular", fixedSize: 29)).frame(width: 22)
            }
            .foregroundStyle(Ink.text)
            .padding(.top, 30)
            Text(Prefs.sizes[at].0).font(Face.ui(14)).foregroundStyle(Ink.soft).padding(.top, 6)
        }
        .sensoryFeedback(.selection, trigger: at)
        .onAppear { Self.up = true }
        .onDisappear { Self.up = false }
        .accessibilityElement()
        .accessibilityLabel("Note size")
        .accessibilityValue(Prefs.sizes[at].0)
        .accessibilityAdjustableAction { d in
            let i = at + (d == .increment ? 1 : -1)
            if Prefs.sizes.indices.contains(i) { size = Prefs.sizes[i].1 }
        }
    }
}

/// The end is the end: the scroll view this sits in stops there and does not stretch past it.
struct NoBounce: UIViewRepresentable {
    final class Finder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var v = superview
            while let u = v, !(u is UIScrollView) { v = u.superview }
            (v as? UIScrollView)?.bounces = false
        }
    }
    func makeUIView(context: Context) -> Finder { let f = Finder(); f.isUserInteractionEnabled = false; return f }
    func updateUIView(_ v: Finder, context: Context) {}
}

/// Every note in one text file.
struct ExportText: Transferable {
    let text: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { e in
            let url = URL.temporaryDirectory.appending(path: "Xchilp notes.txt")
            try e.text.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}

/// A folder for each stack and a file for each note, packed by the phone itself when it is really wanted.
struct ExportZip: Transferable {
    struct File: Sendable { let folder: String, name: String, text: String }
    let files: [File]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .zip) { e in SentTransferredFile(try e.pack()) }
    }

    func pack() throws -> URL {
        let fm = FileManager.default
        let root = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "Xchilp notes")
        for f in files {
            let dir = root.appending(path: Self.safe(f.folder))
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var url = dir.appending(path: Self.safe(f.name) + ".txt"), i = 2
            while fm.fileExists(atPath: url.path) { url = dir.appending(path: Self.safe(f.name) + " \(i).txt"); i += 1 }
            try f.text.write(to: url, atomically: true, encoding: .utf8)
        }
        if files.isEmpty { try fm.createDirectory(at: root, withIntermediateDirectories: true) }
        let out = URL.temporaryDirectory.appending(path: "Xchilp notes.zip")
        try? fm.removeItem(at: out)
        var problem: NSError?, copy: Error?
        NSFileCoordinator().coordinate(readingItemAt: root, options: .forUploading, error: &problem) { made in
            do { try fm.copyItem(at: made, to: out) } catch { copy = error }
        }
        if let problem { throw problem }
        if let copy { throw copy }
        return out
    }

    static func safe(_ t: String) -> String {
        let bad = CharacterSet(charactersIn: "\\/:*?\"<>|").union(.controlCharacters)
        let s = t.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return s.isEmpty ? "Untitled" : String(s.prefix(80))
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
