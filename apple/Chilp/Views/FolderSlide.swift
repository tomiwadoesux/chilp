import SwiftUI
import UIKit

/// The New folder stack: 37 small drawings side by side, shown one at a time while the band slides from top to bottom
/// three times and stops where the new folder will keep it. It runs on its own display clock, so the sheet around it
/// is never redrawn and typing a name never restarts it.
struct FolderSlide: UIViewRepresentable {
    /// Which of the five band positions it stops at.
    let rest: Int
    let name: String
    @Environment(\.accessibilityReduceMotion) private var calm

    func makeUIView(context: Context) -> SlideView { SlideView(rest: [0, 10, 20, 30, 36][rest], calm: calm) }
    func updateUIView(_ v: SlideView, context: Context) { v.write(name) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SlideView, context: Context) -> CGSize? { CGSize(width: 160, height: 160) }
}

final class SlideView: UIView {
    private let pages = CALayer(), band = CALayer()
    private let words = UIView(), title = UILabel(), sub = UILabel()
    private let rest: Int
    private var clock: CADisplayLink?
    private var began: CFTimeInterval = 0
    private var k = -1
    private let calm: Bool

    init(rest: Int, calm: Bool) {
        self.rest = rest
        self.calm = calm
        super.init(frame: CGRect(x: 0, y: 0, width: 160, height: 160))
        isUserInteractionEnabled = false
        pages.contents = UIImage(named: "new-folder-slide")?.cgImage
        band.contents = UIImage(named: "new-folder-band")?.cgImage
        band.backgroundColor = UIColor(Ink.sheet).cgColor
        for l in [pages, band] { l.magnificationFilter = .nearest; l.minificationFilter = .nearest }
        pages.frame = CGRect(x: 0, y: 0, width: 160, height: 160)
        layer.addSublayer(pages)
        words.frame = CGRect(x: 40, y: 21, width: 80, height: 40)
        title.frame = CGRect(x: 0, y: 0, width: 80, height: 14)
        title.font = UIFont(name: "Newsreader-SemiBold", size: 12) ?? .boldSystemFont(ofSize: 12)
        title.textColor = UIColor(Ink.ink)
        sub.frame = CGRect(x: 0, y: 19, width: 80, height: 11)
        sub.font = UIFont(name: "Geist-Regular", size: 8) ?? .systemFont(ofSize: 8)
        sub.textColor = UIColor(Ink.soft)
        sub.text = "No notes yet"
        sub.isHidden = rest == 0   // the band lies over it
        words.addSubview(title); words.addSubview(sub)
        words.alpha = calm ? 1 : 0
        addSubview(words)
        layer.addSublayer(band)
        show(calm ? rest : 0)
    }
    required init?(coder: NSCoder) { fatalError() }

    func write(_ name: String) { title.text = name }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { clock?.invalidate(); clock = nil; return }
        guard !calm, clock == nil, began == 0 else { return }
        began = CACurrentMediaTime() + 0.42
        let c = CADisplayLink(target: self, selector: #selector(turn))
        c.add(to: .main, forMode: .common)
        clock = c
    }

    @objc private func turn(_ c: CADisplayLink) {
        let t = (c.targetTimestamp - began) / 1.9
        guard t > 0 else { return }
        show(Int(Self.place(min(1, t), rest: Double(rest)).rounded()))
        guard t >= 1 else { return }
        c.invalidate(); clock = nil
        UIView.animate(withDuration: 0.3, delay: 0, options: .curveEaseOut) { self.words.alpha = 1 }
    }

    private func show(_ n: Int) {
        guard n != k else { return }
        k = n
        CATransaction.begin(); CATransaction.setDisableActions(true)
        pages.contentsRect = CGRect(x: Double(n) / 37, y: 0, width: 1 / 37, height: 1)
        band.frame = CGRect(x: 24, y: 44 + 2 * n, width: 112, height: 26)
        CATransaction.commit()
    }

    static func place(_ t: Double, rest: Double) -> Double {
        let at = [0, 0.24, 0.38, 0.62, 0.76, 1]
        guard let i = (0..<5).first(where: { t < at[$0 + 1] }) else { return rest }
        let p = (t - at[i]) / (at[i + 1] - at[i])
        switch i {
        case 0, 2: return 36 * ease(p, 0.45, 0.05, 0.35, 1)
        case 1, 3: return 36 * (1 - ease(p, 0.4, 0, 0.6, 1))
        default: return rest * ease(p, 0.3, 0.05, 0.2, 1)
        }
    }

    /// A cubic timing curve, solved for time by halving.
    private static func ease(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        func b(_ s: Double, _ a: Double, _ c: Double) -> Double { 3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * c + s * s * s }
        var lo = 0.0, hi = 1.0
        for _ in 0..<24 { let m = (lo + hi) / 2; if b(m, x1, x2) < x { lo = m } else { hi = m } }
        return b((lo + hi) / 2, y1, y2)
    }
}
