#if canImport(Display)
import Display
#endif
import UIKit

// The card at the top of the AyuGram hub: only the brand. The logo pops in, the name is written out, a band of light
// crosses it, stars twinkle softly and everything leans a little when the phone is tilted. A tap plays the greeting
// again. It is plain UIKit with no list machinery, so it can be drawn and looked at on its own; the list item only
// hosts it. Every loop is a Core Animation animation, so nothing is computed per frame, and nothing moves for people
// who asked the system for less motion.

struct AyuSettingsHero: Equatable {
}

private func ayuHeroColor(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1.0) -> UIColor {
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
}

/// The face of the badge: the system font, heavy, in its rounded design.
private func ayuHeroWordmarkFont(size: CGFloat) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: .heavy)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else {
        return base
    }
    return UIFont(descriptor: descriptor, size: size)
}

private func ayuHeroWordmark(size: CGFloat) -> NSAttributedString {
    return NSAttributedString(string: "AYUGRAM", attributes: [.font: ayuHeroWordmarkFont(size: size), .foregroundColor: UIColor.white, .kern: size * 0.1])
}

private func ayuHeroDot(side: CGFloat) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
        let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) else {
            return
        }
        let center = CGPoint(x: side / 2.0, y: side / 2.0)
        renderer.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0.0, endCenter: center, endRadius: side / 2.0, options: [])
    }
}

final class AyuGramHeroCardView: UIView {
    private let gradient = CAGradientLayer()
    private let beams = UIImageView()
    private let lights = UIView()
    private let blobA = CAGradientLayer()
    private let blobB = CAGradientLayer()
    private let blobC = CAGradientLayer()
    private let topLight = CAGradientLayer()
    private let glow = CAGradientLayer()
    private let starsView = UIView()
    private var stars: [CALayer] = []
    private let glyph = UIImageView()
    private let wordmark = UILabel()
    private let wordmarkMask = CAGradientLayer()
    private let shine = CAGradientLayer()
    private let shineText = UILabel()
    private var beamsSize: CGSize = .zero
    private var wordmarkReady = false
    /// Where each star sits, as a share of the card, and how it twinkles: fixed numbers, so the card always looks the same.
    private static let starSpecs: [(x: CGFloat, y: CGFloat, size: CGFloat, duration: Double, phase: Double)] = [
        (0.07, 0.22, 2.4, 1.7, 0.0), (0.16, 0.74, 3.2, 2.3, 0.6), (0.27, 0.12, 2.0, 1.4, 1.1), (0.33, 0.86, 2.6, 2.8, 0.3),
        (0.46, 0.08, 3.0, 2.0, 0.9), (0.52, 0.92, 2.2, 1.6, 1.5), (0.63, 0.15, 2.6, 2.5, 0.2), (0.71, 0.82, 3.4, 1.9, 0.8),
        (0.79, 0.30, 2.0, 2.2, 1.3), (0.86, 0.68, 2.8, 1.5, 0.4), (0.93, 0.18, 3.0, 2.6, 1.0), (0.95, 0.86, 2.2, 1.8, 0.7),
        (0.40, 0.50, 1.8, 2.4, 1.2), (0.60, 0.55, 1.8, 2.1, 0.5)
    ]
    /// When the greeting last played, so coming back from a sub-page a second later does not replay it.
    private static var lastIntro: CFTimeInterval = 0.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.layer.cornerRadius = 28.0
        self.layer.cornerCurve = .continuous
        self.clipsToBounds = true
        self.layer.borderWidth = 0.5
        self.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor

        self.gradient.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.gradient.colors = [ayuHeroColor(0.47, 0.25, 0.97).cgColor, ayuHeroColor(0.17, 0.11, 0.46).cgColor]
        self.layer.addSublayer(self.gradient)
        self.beams.isUserInteractionEnabled = false
        self.addSubview(self.beams)

        self.lights.isUserInteractionEnabled = false
        self.addSubview(self.lights)
        let blobs = [(self.blobA, ayuHeroColor(0.98, 0.45, 0.86, 0.55)), (self.blobB, ayuHeroColor(0.28, 0.56, 1.0, 0.50)), (self.blobC, ayuHeroColor(0.62, 0.40, 1.0, 0.40))]
        for (blob, color) in blobs {
            blob.type = .radial
            blob.startPoint = CGPoint(x: 0.5, y: 0.5)
            blob.endPoint = CGPoint(x: 1.0, y: 1.0)
            blob.locations = [0.0, 1.0]
            blob.colors = [color.cgColor, color.withAlphaComponent(0.0).cgColor]
            self.lights.layer.addSublayer(blob)
        }
        self.topLight.colors = [UIColor.white.withAlphaComponent(0.16).cgColor, UIColor.white.withAlphaComponent(0.0).cgColor]
        self.topLight.startPoint = CGPoint(x: 0.5, y: 0.0)
        self.topLight.endPoint = CGPoint(x: 0.5, y: 1.0)
        self.layer.addSublayer(self.topLight)

        self.starsView.isUserInteractionEnabled = false
        self.addSubview(self.starsView)
        let dot = ayuHeroDot(side: 12.0).cgImage
        for _ in AyuGramHeroCardView.starSpecs {
            let star = CALayer()
            star.contents = dot
            star.opacity = 0.0
            self.starsView.layer.addSublayer(star)
            self.stars.append(star)
        }

        self.glow.type = .radial
        self.glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.glow.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.glow.colors = [UIColor.white.withAlphaComponent(0.36).cgColor, UIColor.white.withAlphaComponent(0.0).cgColor]
        self.glow.locations = [0.0, 1.0]
        self.layer.addSublayer(self.glow)

        // The logo and the name, the way the badge writes them: the two-tone glyph and the rounded heavy letters.
        self.glyph.image = ayuGramTwoToneGlyphImage(width: 76.0, foreground: .white, secondary: ayuHeroColor(0.82, 0.76, 1.0))
        self.glyph.contentMode = .scaleAspectFit
        self.glyph.isUserInteractionEnabled = false
        self.glyph.layer.shadowColor = UIColor.black.cgColor
        self.glyph.layer.shadowOpacity = 0.30
        self.glyph.layer.shadowRadius = 8.0
        self.glyph.layer.shadowOffset = CGSize(width: 0.0, height: 4.0)
        self.addSubview(self.glyph)

        self.wordmark.isAccessibilityElement = true
        self.wordmark.accessibilityLabel = "AyuGram"
        self.wordmark.layer.shadowColor = UIColor.black.cgColor
        self.wordmark.layer.shadowOpacity = 0.22
        self.wordmark.layer.shadowRadius = 4.0
        self.wordmark.layer.shadowOffset = CGSize(width: 0.0, height: 1.5)
        self.addSubview(self.wordmark)
        // A bright band that crosses the letters now and then. The same letters are its mask.
        self.shine.startPoint = CGPoint(x: 0.0, y: 0.35)
        self.shine.endPoint = CGPoint(x: 1.0, y: 0.65)
        self.shine.colors = [UIColor.white.withAlphaComponent(0.0).cgColor, UIColor.white.withAlphaComponent(0.95).cgColor, UIColor.white.withAlphaComponent(0.0).cgColor]
        self.shine.locations = [-0.5, -0.3, -0.1]
        self.shine.mask = self.shineText.layer
        self.wordmark.layer.addSublayer(self.shine)
        self.wordmarkMask.startPoint = CGPoint(x: 0.0, y: 0.5)
        self.wordmarkMask.endPoint = CGPoint(x: 1.0, y: 0.5)
        self.wordmarkMask.colors = [UIColor.white.cgColor, UIColor.white.cgColor, UIColor.clear.cgColor]

        // Depth: the layers lean against each other a little when the phone is tilted.
        AyuGramHeroCardView.parallax(self.lights, x: 14.0, y: 8.0)
        AyuGramHeroCardView.parallax(self.starsView, x: 6.0, y: 4.0)
        AyuGramHeroCardView.parallax(self.glyph, x: -7.0, y: -4.0)
        AyuGramHeroCardView.parallax(self.wordmark, x: -3.0, y: -2.0)

        // A tap is a small treat: the greeting plays again.
        self.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapped)))
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    private static func parallax(_ view: UIView, x: CGFloat, y: CGFloat) {
        let horizontal = UIInterpolatingMotionEffect(keyPath: "center.x", type: .tiltAlongHorizontalAxis)
        horizontal.minimumRelativeValue = -x
        horizontal.maximumRelativeValue = x
        let vertical = UIInterpolatingMotionEffect(keyPath: "center.y", type: .tiltAlongVerticalAxis)
        vertical.minimumRelativeValue = -y
        vertical.maximumRelativeValue = y
        let group = UIMotionEffectGroup()
        group.motionEffects = [horizontal, vertical]
        view.addMotionEffect(group)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if self.window != nil {
            self.startLoops()
            let now = CACurrentMediaTime()
            if now - AyuGramHeroCardView.lastIntro > 12.0 {
                AyuGramHeroCardView.lastIntro = now
                self.playIntro()
            }
        }
    }

    @objc private func tapped() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        AyuGramHeroCardView.lastIntro = CACurrentMediaTime()
        self.playIntro()
        if UIAccessibility.isReduceMotionEnabled {
            return
        }
        // The name swells for a moment, as if the tap pushed it.
        let swell = CASpringAnimation(keyPath: "transform.scale")
        swell.fromValue = 1.09
        swell.toValue = 1.0
        swell.damping = 9.0
        swell.stiffness = 220.0
        swell.mass = 1.0
        swell.duration = swell.settlingDuration
        self.wordmark.layer.add(swell, forKey: "tap.swell")
    }

    /// The greeting: the logo pops in with a spring, the name is written out from left to right.
    /// Nothing moves for people who asked the system for less motion.
    private func playIntro() {
        if UIAccessibility.isReduceMotionEnabled || !self.wordmarkReady {
            return
        }
        self.glyph.layer.removeAnimation(forKey: "intro.scale")
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = 0.4
        spring.toValue = 1.0
        spring.damping = 10.0
        spring.stiffness = 180.0
        spring.mass = 1.0
        spring.duration = spring.settlingDuration
        self.glyph.layer.add(spring, forKey: "intro.scale")
        let spin = CASpringAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = -0.6
        spin.toValue = 0.0
        spin.damping = 12.0
        spin.stiffness = 140.0
        spin.mass = 1.0
        spin.duration = spin.settlingDuration
        self.glyph.layer.add(spin, forKey: "intro.spin")
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.0
        fade.toValue = 1.0
        fade.duration = 0.28
        self.glyph.layer.add(fade, forKey: "intro.fade")

        self.wordmarkMask.frame = self.wordmark.bounds
        self.wordmark.layer.mask = self.wordmarkMask
        let start: [NSNumber] = [-0.5, -0.4, -0.2]
        let end: [NSNumber] = [1.2, 1.3, 1.5]
        self.wordmarkMask.locations = end
        let wipe = CABasicAnimation(keyPath: "locations")
        wipe.fromValue = start
        wipe.toValue = end
        wipe.duration = 1.0
        wipe.beginTime = CACurrentMediaTime() + 0.18
        wipe.fillMode = .backwards
        wipe.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.2, 1.0)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.wordmark.layer.mask = nil
        }
        self.wordmarkMask.add(wipe, forKey: "intro.wipe")
        CATransaction.commit()
        // The name rises into place while it is written.
        let rise = CASpringAnimation(keyPath: "transform.translation.y")
        rise.fromValue = 10.0
        rise.toValue = 0.0
        rise.damping = 14.0
        rise.stiffness = 160.0
        rise.mass = 1.0
        rise.duration = rise.settlingDuration
        rise.beginTime = CACurrentMediaTime() + 0.14
        rise.fillMode = .backwards
        self.wordmark.layer.add(rise, forKey: "intro.rise")
    }

    /// Slow loops that keep the card alive: lights wander behind it, stars twinkle, the logo floats and tilts, a band
    /// of light crosses the name every few seconds and a glow breathes behind the logo. Restarted whenever the card
    /// comes back on screen, because the system drops running animations when the app goes to the background.
    private func startLoops() {
        if UIAccessibility.isReduceMotionEnabled {
            for layer in [self.blobA, self.blobB, self.blobC, self.shine, self.glow] {
                layer.removeAllAnimations()
            }
            self.glyph.layer.removeAnimation(forKey: "float")
            self.glyph.layer.removeAnimation(forKey: "tilt")
            for (index, star) in self.stars.enumerated() {
                star.removeAllAnimations()
                star.opacity = Float(0.25 + 0.35 * Double(index % 3) / 2.0)
            }
            return
        }
        func drift(_ layer: CALayer, dx: CGFloat, dy: CGFloat, duration: CFTimeInterval) {
            if layer.animation(forKey: "drift") != nil {
                return
            }
            let animation = CABasicAnimation(keyPath: "transform")
            animation.fromValue = NSValue(caTransform3D: CATransform3DMakeTranslation(-dx, -dy, 0.0))
            animation.toValue = NSValue(caTransform3D: CATransform3DMakeTranslation(dx, dy, 0.0))
            animation.duration = duration
            animation.autoreverses = true
            animation.repeatCount = .infinity
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: "drift")
        }
        drift(self.blobA, dx: 40.0, dy: 24.0, duration: 6.5)
        drift(self.blobB, dx: -34.0, dy: -20.0, duration: 8.0)
        drift(self.blobC, dx: 26.0, dy: -28.0, duration: 9.5)

        for (index, star) in self.stars.enumerated() where star.animation(forKey: "twinkle") == nil {
            let spec = AyuGramHeroCardView.starSpecs[index]
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = 0.05
            twinkle.toValue = 0.95
            twinkle.duration = spec.duration
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.beginTime = CACurrentMediaTime() + spec.phase
            twinkle.fillMode = .backwards
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            star.add(twinkle, forKey: "twinkle")
            let float = CABasicAnimation(keyPath: "transform.translation.y")
            float.fromValue = 0.0
            float.toValue = -10.0 - CGFloat(index % 4) * 3.0
            float.duration = spec.duration * 3.0
            float.autoreverses = true
            float.repeatCount = .infinity
            float.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            star.add(float, forKey: "float")
        }

        if self.glyph.layer.animation(forKey: "float") == nil {
            let float = CABasicAnimation(keyPath: "transform.translation.y")
            float.fromValue = -3.0
            float.toValue = 3.0
            float.duration = 2.8
            float.autoreverses = true
            float.repeatCount = .infinity
            float.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.glyph.layer.add(float, forKey: "float")
        }
        if self.glyph.layer.animation(forKey: "tilt") == nil {
            let tilt = CABasicAnimation(keyPath: "transform.rotation.z")
            tilt.fromValue = -0.045
            tilt.toValue = 0.045
            tilt.duration = 3.7
            tilt.autoreverses = true
            tilt.repeatCount = .infinity
            tilt.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.glyph.layer.add(tilt, forKey: "tilt")
        }

        if self.shine.animation(forKey: "sweep") == nil {
            let sweep = CAKeyframeAnimation(keyPath: "locations")
            sweep.values = [[-0.5, -0.3, -0.1], [1.1, 1.3, 1.5], [1.1, 1.3, 1.5]]
            sweep.keyTimes = [0.0, 0.3, 1.0]
            sweep.timingFunctions = [CAMediaTimingFunction(name: .easeInEaseOut), CAMediaTimingFunction(name: .linear)]
            sweep.duration = 3.6
            sweep.beginTime = CACurrentMediaTime() + 1.4
            sweep.fillMode = .backwards
            sweep.repeatCount = .infinity
            self.shine.add(sweep, forKey: "sweep")
        }
        if self.glow.animation(forKey: "breathe") == nil {
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 0.4
            breathe.toValue = 1.0
            breathe.duration = 2.2
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.glow.add(breathe, forKey: "breathe")
            let pulse = CABasicAnimation(keyPath: "transform.scale")
            pulse.fromValue = 0.9
            pulse.toValue = 1.12
            pulse.duration = 2.2
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            self.glow.add(pulse, forKey: "pulse")
        }
    }

    /// Lays the card out for a width and returns its height.
    @discardableResult
    func update(hero: AyuSettingsHero, width: CGFloat, animated: Bool) -> CGFloat {
        let height: CGFloat = 138.0

        // The logo and the name as one group in the middle of the card. The name shrinks on a narrow screen until the
        // group fits.
        let glyphWidth: CGFloat = 76.0
        let glyphHeight = ceil(glyphWidth * 251.0 / 304.0)
        let gap: CGFloat = 18.0
        var fontSize: CGFloat = 36.0
        var wordmarkWidth: CGFloat = 0.0
        while true {
            let text = ayuHeroWordmark(size: fontSize)
            self.wordmark.attributedText = text
            self.shineText.attributedText = text
            wordmarkWidth = ceil(self.wordmark.sizeThatFits(CGSize(width: 400.0, height: 80.0)).width)
            if fontSize <= 22.0 || glyphWidth + gap + wordmarkWidth <= width - 36.0 {
                break
            }
            fontSize -= 1.0
        }
        let wordmarkHeight = ceil(self.wordmark.sizeThatFits(CGSize(width: 400.0, height: 80.0)).height)
        let groupWidth = glyphWidth + gap + wordmarkWidth
        let originX = floor((width - groupWidth) / 2.0)
        self.glyph.frame = CGRect(x: originX, y: floor((height - glyphHeight) / 2.0), width: glyphWidth, height: glyphHeight)
        let blockX = originX + glyphWidth + gap
        self.wordmark.frame = CGRect(x: blockX, y: floor((height - wordmarkHeight) / 2.0), width: wordmarkWidth + 2.0, height: wordmarkHeight)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.gradient.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        self.lights.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        self.starsView.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height)
        for (index, star) in self.stars.enumerated() {
            let spec = AyuGramHeroCardView.starSpecs[index]
            star.bounds = CGRect(x: 0.0, y: 0.0, width: spec.size * 2.2, height: spec.size * 2.2)
            star.position = CGPoint(x: spec.x * width, y: spec.y * height)
        }
        self.topLight.frame = CGRect(x: 0.0, y: 0.0, width: width, height: height * 0.55)
        self.shine.frame = self.wordmark.bounds
        self.shineText.frame = self.wordmark.bounds
        self.glow.bounds = CGRect(x: 0.0, y: 0.0, width: 190.0, height: 190.0)
        self.glow.position = CGPoint(x: self.glyph.frame.midX, y: self.glyph.frame.midY)
        let blobSide = width * 0.95
        self.blobA.bounds = CGRect(x: 0.0, y: 0.0, width: blobSide, height: blobSide)
        self.blobA.position = CGPoint(x: width * 0.92, y: height * 0.05)
        self.blobB.bounds = CGRect(x: 0.0, y: 0.0, width: blobSide, height: blobSide)
        self.blobB.position = CGPoint(x: width * 0.05, y: height * 1.0)
        self.blobC.bounds = CGRect(x: 0.0, y: 0.0, width: blobSide * 0.7, height: blobSide * 0.7)
        self.blobC.position = CGPoint(x: width * 0.5, y: height * 0.55)
        CATransaction.commit()
        self.wordmarkReady = true

        let size = CGSize(width: width, height: height)
        if self.beamsSize != size {
            self.beamsSize = size
            self.beams.image = ayuGramBeamsImage(size: size, color: UIColor.white.withAlphaComponent(0.075))
        }
        self.beams.frame = CGRect(origin: .zero, size: size)
        self.startLoops()
        return height
    }
}
