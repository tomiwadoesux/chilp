import SwiftUI
import UIKit
import CoreImage

/// The circle of blur and white that grows out of the New note button and runs back into it.
struct Bloom: UIViewRepresentable {
    let state: Compose
    let center: CGPoint
    let calm: Bool
    /// The screen is covered by another page: change without playing anything.
    let jump: Bool
    func makeUIView(context: Context) -> BloomView { BloomView() }
    func updateUIView(_ v: BloomView, context: Context) { v.go(state, center: center, calm: calm, jump: jump) }
}

/// Everything here is drawn from one radius, which starts at the button's own edge. Five blurred pictures of the screen
/// sit on top of each other, each one softer and each cut to a smaller share of the radius, so the blur is strongest at
/// the button and fades to nothing at the leading edge. The white wash follows the same radius. Listening is a second
/// circle that grows the same way. Only layer transforms are animated, so the phone's own compositor draws every frame.
final class BloomView: UIView {
    static let opening = 0.65, closing = 0.36

    private let picture = CALayer()
    private var blurs: [CALayer] = []
    private var masks: [CAGradientLayer] = []
    private let wash = CAGradientLayer()
    private let disc = CAGradientLayer()
    private let full = CALayer()
    private let fullMask = CAGradientLayer()
    private var state = Compose.idle
    private var reach: CGFloat = 1200
    private var shot = 0
    private static let context = CIContext(options: [.cacheIntermediates: false])

    private static let shares: [(CGFloat, CGFloat)] = [(0.8, 1), (0.56, 0.82), (0.36, 0.6), (0.18, 0.4), (0.08, 0.25)]
    /// What the layered blurs of the drawing add up to, from the edge to the button.
    private static let sigma: [Double] = [2, 3.6, 6.2, 10.1, 15]
    private static let start: CGFloat = 28
    private static let veil = UIColor.white.withAlphaComponent(0.76).cgColor

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        layer.addSublayer(picture)
        for (a, b) in Self.shares {
            let l = CALayer(), m = CAGradientLayer()
            radial(m, [(1, 0), (1, a), (0, b)], .black)
            l.mask = m
            picture.addSublayer(l)
            blurs.append(l); masks.append(m)
        }
        radial(wash, [(0.95, 0), (0.95, 0.06), (0.74, 0.28), (0.3, 0.56), (0, 0.86)], .white)
        radial(disc, [(1, 0), (1, 0.7), (0.55, 0.86), (0, 1)], .white)
        radial(fullMask, [(1, 0), (1, 0.74), (0, 1)], .black)
        disc.opacity = 0
        full.mask = fullMask
        layer.addSublayer(wash); layer.addSublayer(disc); layer.addSublayer(full)
        full.backgroundColor = Self.veil
    }
    required init?(coder: NSCoder) { fatalError() }

    private func radial(_ g: CAGradientLayer, _ stops: [(CGFloat, CGFloat)], _ c: UIColor) {
        g.type = .radial
        g.colors = stops.map { c.withAlphaComponent($0.0).cgColor }
        g.locations = stops.map { NSNumber(value: Double($0.1)) }
        g.startPoint = CGPoint(x: 0.5, y: 0.5); g.endPoint = CGPoint(x: 1, y: 1)
    }
    private var rings: [CALayer] { [wash, disc] + masks }

    func go(_ new: Compose, center: CGPoint, calm: Bool, jump: Bool) {
        guard new != state else { return }
        let was = state
        state = new
        if jump || window == nil {
            if new == .idle { isHidden = true; reset() }
            return
        }
        if was == .idle {
            if isHidden { place(center); takePicture() }   // still closing: keep the picture, turn round from where it is
            isHidden = false
        }
        let white = new == .hear || new == .solid
        if new == .open || new == .hear { set(full, "backgroundColor", Self.veil) }
        if calm {
            // Less motion: the same end state, faded in and out.
            if new != .idle {
                grow(rings, to: reach, 0); grow([fullMask], to: white ? reach : Self.start, 0)
                if was == .idle { alpha = 0 }
                UIView.animate(withDuration: 0.25, delay: 0, options: .beginFromCurrentState) { self.alpha = 1 }
            } else {
                UIView.animate(withDuration: 0.25, delay: 0, options: .beginFromCurrentState) { self.alpha = 0 } completion: { [weak self] _ in self?.finishClosing() }
            }
        } else if new == .idle {
            let back = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in self?.finishClosing() }
            grow(rings, to: Self.start, Self.closing, back)
            grow([fullMask], to: Self.start, Self.closing * 0.84, back)
            shrink(1, Self.closing)
            CATransaction.commit()
        } else {
            let out = CAMediaTimingFunction(controlPoints: 0.4, 0.05, 0.25, 1)
            if was == .idle {
                grow(rings, to: reach, Self.opening, out)
                shrink(0.97, 0.5)
                // The near-solid white disc that is seen leaving the button; it thins out as it grows.
                let d = CAKeyframeAnimation(keyPath: "opacity")
                d.values = [0.92, 0.92, 0]; d.keyTimes = [0, 0.3, 1]; d.duration = Self.opening
                d.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeOut)]
                disc.add(d, forKey: "disc")
            }
            if white != (was == .hear || was == .solid) { grow([fullMask], to: white ? reach : Self.start, Self.opening * 0.9, out) }
        }
        if new == .solid {
            let c = CABasicAnimation(keyPath: "backgroundColor")
            c.fromValue = full.presentation()?.backgroundColor ?? full.backgroundColor
            c.duration = 0.3
            set(full, "backgroundColor", UIColor(Ink.paper).cgColor)
            full.add(c, forKey: "paper")
        }
    }

    private func finishClosing() {
        guard state == .idle else { return }   // opened again before it finished closing
        isHidden = true
        reset()
    }

    private func reset() {
        shot += 1
        alpha = 1
        for l in blurs { set(l, "contents", nil) }
        for l in rings + [fullMask, picture] { l.removeAllAnimations() }
        grow(rings + [fullMask], to: Self.start, 0)
        shrink(1, 0)
    }

    private func set(_ l: CALayer, _ key: String, _ v: Any?) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        l.setValue(v, forKey: key)
        CATransaction.commit()
    }

    /// Centre everything on the button as it is on the screen now.
    private func place(_ global: CGPoint) {
        let spot = convert(global, from: nil)
        let far = [CGPoint.zero, CGPoint(x: bounds.maxX, y: 0), CGPoint(x: 0, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)]
            .map { hypot($0.x - spot.x, $0.y - spot.y) }.max() ?? 860
        reach = max(1, far * 1.69)   // 1450 on the 390 by 844 drawing
        CATransaction.begin(); CATransaction.setDisableActions(true)
        picture.transform = CATransform3DIdentity
        picture.anchorPoint = CGPoint(x: spot.x / max(1, bounds.width), y: spot.y / max(1, bounds.height))
        picture.bounds = bounds; picture.position = spot
        for l in blurs { l.frame = bounds }
        full.frame = bounds
        for g in rings + [fullMask] {
            g.transform = CATransform3DIdentity
            g.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            g.position = spot
            g.transform = CATransform3DMakeScale(Self.start / reach, Self.start / reach, 1)
        }
        CATransaction.commit()
    }

    private func grow(_ ls: [CALayer], to r: CGFloat, _ time: Double, _ curve: CAMediaTimingFunction? = nil) {
        for l in ls { move(l, CATransform3DMakeScale(r / reach, r / reach, 1), time, curve) }
    }
    private func shrink(_ s: CGFloat, _ time: Double) {
        move(picture, CATransform3DMakeScale(s, s, 1), time, CAMediaTimingFunction(controlPoints: 0.22, 0.9, 0.24, 1))
    }
    /// From wherever it is right now, so a change of mind half way never jumps.
    private func move(_ l: CALayer, _ to: CATransform3D, _ time: Double, _ curve: CAMediaTimingFunction?) {
        let from = l.animation(forKey: "r") == nil ? l.transform : (l.presentation()?.transform ?? l.transform)
        set(l, "transform", NSValue(caTransform3D: to))
        guard time > 0 else { l.removeAnimation(forKey: "r"); return }
        let a = CABasicAnimation(keyPath: "transform")
        a.fromValue = NSValue(caTransform3D: from); a.toValue = NSValue(caTransform3D: to)
        a.duration = time; a.timingFunction = curve
        l.add(a, forKey: "r")
    }

    /// Photograph the screen as it is and blur it five ways, off the main thread.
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
                    self.set(self.blurs[i], "contents", out)
                }
            }
        }
    }
}
