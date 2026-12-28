#if DEBUG
import SwiftUI
import UIKit

/// For tests only, with "-logTouches YES": writes down every finger that lands and lifts, so a lost tap can be told from one that never came.
final class TouchLog: UIGestureRecognizer {
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { say("down", t) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { say("up", t); state = .failed }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { say("cancelled", t); state = .failed }
    private func say(_ what: String, _ t: Set<UITouch>) {
        for x in t { let p = x.location(in: nil); NSLog("SPEECH touch %@ %.0f,%.0f on %@", what, p.x, p.y, String(describing: x.view.map { type(of: $0) } as Any)) }
    }
}

struct TouchLogger: UIViewRepresentable {
    final class V: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, UserDefaults.standard.bool(forKey: "logTouches"), !(window.gestureRecognizers ?? []).contains(where: { $0 is TouchLog }) else { return }
            let g = TouchLog(); g.cancelsTouchesInView = false; g.delaysTouchesEnded = false
            window.addGestureRecognizer(g)
        }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: V, context: Context) {}
}
#endif
