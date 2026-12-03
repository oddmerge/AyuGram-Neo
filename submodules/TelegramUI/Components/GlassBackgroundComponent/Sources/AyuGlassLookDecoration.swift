import Foundation
import UIKit
import Display
import ComponentFlow

/// The outline and the glow that the extra appearance plugin lays around a piece of glass. The glow is a few rings drawn
/// outside the edge, each fainter than the one before, so nothing is ever drawn under the glass (which is see-through and
/// would take its colour); the outline sits in front, drawn inside the edge. With flowing colours a conic gradient turns
/// behind a mask that is the outline itself.
final class AyuGlassLookDecoration {
    /// Behind the glass.
    let back = CALayer()
    /// In front of the glass.
    let front = CALayer()

    private var glowRings: [CAShapeLayer] = []
    private let outline = CAShapeLayer()
    private let flowHost = CALayer()
    private let flowMask = CAShapeLayer()
    private let flowGradient = CAGradientLayer()

    init() {
        self.outline.fillColor = UIColor.clear.cgColor
        self.outline.lineCap = .round
        self.front.addSublayer(self.outline)

        self.flowMask.fillColor = UIColor.clear.cgColor
        self.flowMask.strokeColor = UIColor.white.cgColor
        self.flowHost.mask = self.flowMask
        self.flowGradient.type = .conic
        self.flowGradient.startPoint = CGPoint(x: 0.5, y: 0.5)
        self.flowGradient.endPoint = CGPoint(x: 0.5, y: 0.0)
        self.flowHost.addSublayer(self.flowGradient)
        self.front.addSublayer(self.flowHost)
    }

    static func path(rect: CGRect, radii: GlassBackgroundView.CornerRadii, inset: CGFloat) -> CGPath {
        let rect = rect.insetBy(dx: inset, dy: inset)
        let topLeft = max(0.0, radii.topLeft - inset)
        let topRight = max(0.0, radii.topRight - inset)
        let bottomRight = max(0.0, radii.bottomRight - inset)
        let bottomLeft = max(0.0, radii.bottomLeft - inset)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX + topLeft, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - topRight, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + topRight), radius: topRight)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomRight))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - bottomRight, y: rect.maxY), radius: bottomRight)
        path.addLine(to: CGPoint(x: rect.minX + bottomLeft, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - bottomLeft), radius: bottomLeft)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + topLeft))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + topLeft, y: rect.minY), radius: topLeft)
        path.closeSubpath()
        return path
    }

    func update(look: AyuGlassLook, size: CGSize, radii: GlassBackgroundView.CornerRadii, visible: Bool, transition: ComponentTransition) {
        let bounds = CGRect(origin: CGPoint(), size: size)
        self.front.opacity = visible ? 1.0 : 0.0
        self.back.opacity = visible ? 1.0 : 0.0

        // The glow: rings outside the edge that fade out.
        if look.hasGlow {
            let count = max(3, min(10, look.glowSize / 2))
            while self.glowRings.count < count {
                let ring = CAShapeLayer()
                ring.fillColor = UIColor.clear.cgColor
                self.back.addSublayer(ring)
                self.glowRings.append(ring)
            }
            while self.glowRings.count > count {
                self.glowRings.removeLast().removeFromSuperlayer()
            }
            self.back.frame = bounds
            let step = CGFloat(look.glowSize) / CGFloat(count)
            for (index, ring) in self.glowRings.enumerated() {
                let outset = step * (CGFloat(index) + 0.5)
                let fade = 1.0 - (CGFloat(index) + 0.5) / CGFloat(count)
                ring.frame = bounds
                ring.lineWidth = step * 1.05
                ring.strokeColor = UIColor(ayuRGB: look.glowColor, percent: 100).withAlphaComponent(CGFloat(look.glowAlpha) / 100.0 * fade * fade * 0.85).cgColor
                ring.path = AyuGlassLookDecoration.path(rect: bounds, radii: radii, inset: -outset)
            }
        } else {
            for ring in self.glowRings {
                ring.removeFromSuperlayer()
            }
            self.glowRings.removeAll()
        }

        // The outline.
        if look.hasOutline {
            let width = CGFloat(look.outlineWidth) / 10.0
            let path = AyuGlassLookDecoration.path(rect: bounds, radii: radii, inset: width / 2.0)
            self.front.frame = bounds
            let color = UIColor(ayuRGB: look.outlineColor, percent: look.outlineAlpha)
            if look.flowing {
                self.outline.isHidden = true
                self.flowHost.isHidden = false
                self.flowHost.frame = bounds
                self.flowMask.frame = CGRect(origin: CGPoint(), size: size)
                self.flowMask.lineWidth = width
                self.flowMask.path = path
                let side = max(size.width, size.height) * 1.7
                self.flowGradient.bounds = CGRect(x: 0.0, y: 0.0, width: side, height: side)
                self.flowGradient.position = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
                if look.outlineColor2 != 0 {
                    let second = UIColor(ayuRGB: look.outlineColor2, percent: look.outlineAlpha)
                    self.flowGradient.colors = [color.cgColor, second.cgColor, color.cgColor]
                    self.flowGradient.locations = [0.0, 0.5, 1.0]
                } else {
                    // One colour: a light that runs along the outline.
                    self.flowGradient.colors = [color.withAlphaComponent(0.12).cgColor, color.cgColor, color.withAlphaComponent(0.12).cgColor, color.withAlphaComponent(0.12).cgColor]
                    self.flowGradient.locations = [0.0, 0.14, 0.38, 1.0]
                }
                if self.flowGradient.animation(forKey: "flow") == nil && !UIAccessibility.isReduceMotionEnabled {
                    let spin = CABasicAnimation(keyPath: "transform.rotation.z")
                    spin.fromValue = 0.0
                    spin.toValue = Double.pi * 2.0
                    spin.duration = 3.6
                    spin.repeatCount = .infinity
                    spin.isRemovedOnCompletion = false
                    self.flowGradient.add(spin, forKey: "flow")
                }
            } else {
                self.flowHost.isHidden = true
                self.flowGradient.removeAnimation(forKey: "flow")
                self.outline.isHidden = false
                self.outline.frame = CGRect(origin: CGPoint(), size: size)
                self.outline.lineWidth = width
                self.outline.strokeColor = color.cgColor
                self.outline.lineDashPattern = look.dashed ? [NSNumber(value: Double(width * 4.0)), NSNumber(value: Double(width * 3.0))] : nil
                self.outline.path = path
            }
        } else {
            self.outline.isHidden = true
            self.flowHost.isHidden = true
            self.flowGradient.removeAnimation(forKey: "flow")
        }
    }
}
