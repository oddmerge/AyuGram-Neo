import Foundation
import UIKit
import QuartzCore
import SGSimpleSettings

private final class AyuGramGhostTicker: NSObject {
    static let shared = AyuGramGhostTicker()

    private final class Weak {
        weak var ghost: AyuGramGhostView?

        init(_ ghost: AyuGramGhostView) {
            self.ghost = ghost
        }
    }

    private var ghosts: [Weak] = []
    private var link: CADisplayLink?
    private var leanObserver: NSObjectProtocol?

    override init() {
        super.init()
        self.leanObserver = AyuGramBackgroundLean.observe({ [weak self] isActive in
            self?.link?.isPaused = isActive
        })
    }

    func add(_ ghost: AyuGramGhostView) {
        self.ghosts.removeAll(where: { $0.ghost == nil || $0.ghost === ghost })
        self.ghosts.append(Weak(ghost))
        if self.link == nil {
            let link = CADisplayLink(target: self, selector: #selector(self.tick))
            if #available(iOS 15.0, *) {
                link.preferredFrameRateRange = CAFrameRateRange(minimum: 30.0, maximum: 60.0, preferred: 60.0)
            }
            link.isPaused = AyuGramBackgroundLean.isActive
            link.add(to: .main, forMode: .common)
            self.link = link
        }
    }

    func remove(_ ghost: AyuGramGhostView) {
        self.ghosts.removeAll(where: { $0.ghost == nil || $0.ghost === ghost })
        if self.ghosts.isEmpty {
            self.link?.invalidate()
            self.link = nil
        }
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        for item in self.ghosts {
            if let ghost = item.ghost, ghost.isOnScreen {
                ghost.step(now: now)
            }
        }
        self.ghosts.removeAll(where: { $0.ghost == nil })
        if self.ghosts.isEmpty {
            self.link?.invalidate()
            self.link = nil
        }
    }
}

public final class AyuGramGhostView: UIView {
    private let floatView = UIView()
    private let gradient = CAGradientLayer()
    private let shape = CAShapeLayer()
    private let eyes = [CALayer(), CALayer()]
    private let seed = Double.random(in: 0.0 ..< 10.0)
    private var look = CGPoint()
    private var winkUntil: Double = 0.0
    private var hopStart: Double = -10.0

    public var lookTarget: CGPoint?
    public var squint = false
    public var idle = true

    public var colors: (UIColor, UIColor) = (.white, UIColor(white: 0.62, alpha: 1.0)) {
        didSet {
            self.gradient.colors = [self.colors.0.cgColor, self.colors.1.cgColor]
        }
    }

    public var eyeColor: UIColor = .black {
        didSet {
            for eye in self.eyes {
                eye.backgroundColor = self.eyeColor.cgColor
            }
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)

        self.isUserInteractionEnabled = false
        self.floatView.isUserInteractionEnabled = false
        self.addSubview(self.floatView)
        self.gradient.startPoint = CGPoint(x: 0.5, y: 0.0)
        self.gradient.endPoint = CGPoint(x: 0.5, y: 1.0)
        self.gradient.colors = [self.colors.0.cgColor, self.colors.1.cgColor]
        self.gradient.mask = self.shape
        self.floatView.layer.addSublayer(self.gradient)
        for eye in self.eyes {
            eye.backgroundColor = self.eyeColor.cgColor
            self.floatView.layer.addSublayer(eye)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layoutSubviews() {
        super.layoutSubviews()

        let size = self.bounds.size
        self.floatView.bounds = CGRect(origin: CGPoint(), size: size)
        self.floatView.center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gradient.frame = CGRect(origin: CGPoint(), size: size)
        self.shape.frame = self.gradient.bounds
        let s = min(size.width, size.height)
        let ox = (size.width - s) / 2.0
        let oy = (size.height - s) / 2.0
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            return CGPoint(x: ox + x * s, y: oy + y * s)
        }
        let path = UIBezierPath()
        let head = p(0.5, 0.42)
        path.append(UIBezierPath(arcCenter: head, radius: 0.33 * s, startAngle: 0.0, endAngle: .pi * 2.0, clockwise: true))
        path.append(UIBezierPath(rect: CGRect(origin: p(0.17, 0.42), size: CGSize(width: 0.66 * s, height: 0.38 * s))))
        for x in [0.28, 0.5, 0.72] as [CGFloat] {
            path.append(UIBezierPath(arcCenter: p(x, 0.8), radius: 0.11 * s, startAngle: 0.0, endAngle: .pi * 2.0, clockwise: true))
        }
        self.shape.path = path.cgPath
        self.shape.fillRule = .nonZero
        CATransaction.commit()
        self.step(now: CACurrentMediaTime())
    }

    /// Hidden, transparent or off-window ghosts are not animated: nobody would see the work.
    fileprivate var isOnScreen: Bool {
        guard self.window != nil else {
            return false
        }
        var view: UIView? = self
        while let current = view {
            if current.isHidden || current.alpha < 0.01 {
                return false
            }
            view = current.superview
        }
        return true
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()

        if self.window != nil {
            AyuGramGhostTicker.shared.add(self)
        } else {
            AyuGramGhostTicker.shared.remove(self)
        }
    }

    public func wink() {
        self.winkUntil = CACurrentMediaTime() + 0.22
    }

    public func hop() {
        self.hopStart = CACurrentMediaTime()
        self.wink()
    }

    fileprivate func step(now: Double) {
        let size = self.bounds.size
        let s = min(size.width, size.height)
        guard s > 0.0 else {
            return
        }
        let reduce = UIAccessibility.isReduceMotionEnabled
        let t = now + self.seed
        var bob: CGFloat = 0.0
        var tilt: CGFloat = 0.0
        if self.idle && !reduce {
            bob = CGFloat(sin(t * 2.2)) * max(1.2, s * 0.05)
            tilt = CGFloat(sin(t * 1.1)) * 4.0 * .pi / 180.0
        }
        let hop = now - self.hopStart
        if hop >= 0.0 && hop < 0.5 {
            let k = hop / 0.5
            bob -= CGFloat(sin(k * .pi)) * s * 0.28
        }
        self.floatView.transform = CGAffineTransform(translationX: 0.0, y: bob).rotated(by: tilt)

        var target = CGPoint()
        if let lookTarget = self.lookTarget {
            target = lookTarget
        } else if self.idle && !reduce {
            target = CGPoint(x: CGFloat((sin(t * 0.45) * 2.5).rounded()) * 0.2, y: 0.0)
        }
        self.look.x += (target.x - self.look.x) * 0.18
        self.look.y += (target.y - self.look.y) * 0.18

        let blink = !reduce && (t.truncatingRemainder(dividingBy: 3.7)) < 0.13
        let ox = (size.width - s) / 2.0
        let oy = (size.height - s) / 2.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, eye) in self.eyes.enumerated() {
            var width = 0.12 * s
            var height = 0.18 * s
            if self.squint {
                width = 0.13 * s
                height = 0.045 * s
            } else if index == 1 && now < self.winkUntil {
                width = 0.14 * s
                height = 0.03 * s
            } else if blink {
                height = 0.025 * s
            }
            let cx = ox + ((index == 0 ? 0.4 : 0.62) + self.look.x * 0.05) * s
            let cy = oy + (0.45 + self.look.y * 0.045) * s
            eye.frame = CGRect(x: cx - width / 2.0, y: cy - height / 2.0, width: width, height: height)
            eye.cornerRadius = min(width, height) / 2.0
        }
        CATransaction.commit()
    }
}

extension UIColor {
    func ayuMix(_ other: UIColor, alpha: CGFloat) -> UIColor {
        var r1: CGFloat = 0.0, g1: CGFloat = 0.0, b1: CGFloat = 0.0, a1: CGFloat = 0.0
        var r2: CGFloat = 0.0, g2: CGFloat = 0.0, b2: CGFloat = 0.0, a2: CGFloat = 0.0
        self.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let k = max(0.0, min(1.0, alpha))
        return UIColor(red: r1 + (r2 - r1) * k, green: g1 + (g2 - g1) * k, blue: b1 + (b2 - b1) * k, alpha: a1 + (a2 - a1) * k)
    }
}
