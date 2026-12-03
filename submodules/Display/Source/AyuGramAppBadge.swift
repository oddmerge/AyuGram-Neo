import CoreText
import SGSimpleSettings
import UIKit

// The badge is a capsule the size of the Dynamic Island: the logo, a clear gap, then the name. Everything is drawn
// as vector paths, never through an image mask, so the word can never come out flipped. Letters are placed by their
// ink with one gap between them: a single tracking value on a heavy face leaves A, Y and M looking crooked.

private func ayuBadgeColor(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1.0) -> UIColor {
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
}

/// A soft round light inside the capsule. The centre is a fraction of the width and the height, the radius a multiple
/// of the badge height.
private struct AyuBadgeGlow {
    var color: UIColor
    var x: CGFloat
    var y: CGFloat
    var radius: CGFloat
}

private struct AyuBadgePalette {
    /// The base colour, left to right.
    var fill: [UIColor]
    var glows: [AyuBadgeGlow]
    /// The one-point rim, left to right.
    var rim: [UIColor]
    var foreground: UIColor
    var secondary: UIColor
    /// Light spilling out of the logo.
    var glyphGlow: UIColor
    var text: UIColor
    /// One gradient across the whole name. Colouring each letter on its own is what made the word look uneven.
    var tint: [UIColor]?
    var textShadow: UIColor?
    var textGlow: UIColor?
    var shade: CGFloat
}

private func ayuBadgePalette(_ style: AyuGramAppBadgeSettings.Style) -> AyuBadgePalette {
    switch style {
    case .black:
        return AyuBadgePalette(
            fill: [.black],
            glows: [AyuBadgeGlow(color: ayuBadgeColor(0.58, 0.38, 1.0, 0.26), x: 0.17, y: 0.55, radius: 1.05)],
            rim: [UIColor.white.withAlphaComponent(0.30), UIColor.white.withAlphaComponent(0.12), UIColor.white.withAlphaComponent(0.30)],
            foreground: .white,
            secondary: ayuBadgeColor(0.80, 0.72, 1.0),
            glyphGlow: ayuBadgeColor(0.62, 0.44, 1.0, 0.65),
            text: .white,
            tint: nil,
            textShadow: nil,
            textGlow: nil,
            shade: 0.0
        )
    case .violet:
        return AyuBadgePalette(
            fill: [ayuBadgeColor(0.22, 0.08, 0.53), ayuBadgeColor(0.39, 0.17, 0.80), ayuBadgeColor(0.58, 0.33, 1.0)],
            glows: [
                AyuBadgeGlow(color: UIColor.white.withAlphaComponent(0.24), x: 0.17, y: 0.45, radius: 0.95),
                AyuBadgeGlow(color: ayuBadgeColor(0.92, 0.50, 1.0, 0.34), x: 0.96, y: 0.10, radius: 1.15)
            ],
            rim: [UIColor.white.withAlphaComponent(0.42), UIColor.white.withAlphaComponent(0.16), UIColor.white.withAlphaComponent(0.34)],
            foreground: .white,
            secondary: ayuBadgeColor(0.90, 0.82, 1.0),
            glyphGlow: UIColor.white.withAlphaComponent(0.50),
            text: .white,
            tint: nil,
            textShadow: UIColor.black.withAlphaComponent(0.32),
            textGlow: nil,
            shade: 0.22
        )
    case .aurora:
        let stops = [ayuBadgeColor(0.66, 0.54, 1.0), ayuBadgeColor(0.99, 0.47, 0.79), ayuBadgeColor(1.0, 0.76, 0.46)]
        return AyuBadgePalette(
            fill: [ayuBadgeColor(0.03, 0.03, 0.055), ayuBadgeColor(0.085, 0.055, 0.125), ayuBadgeColor(0.045, 0.04, 0.075)],
            glows: [
                AyuBadgeGlow(color: stops[0].withAlphaComponent(0.34), x: 0.15, y: 0.55, radius: 1.05),
                AyuBadgeGlow(color: stops[1].withAlphaComponent(0.22), x: 0.56, y: 1.05, radius: 1.30),
                AyuBadgeGlow(color: stops[2].withAlphaComponent(0.20), x: 0.96, y: 0.15, radius: 1.10)
            ],
            rim: [stops[0].withAlphaComponent(0.85), stops[1].withAlphaComponent(0.55), stops[2].withAlphaComponent(0.85)],
            foreground: stops[0],
            secondary: stops[1],
            glyphGlow: stops[0].withAlphaComponent(0.60),
            text: .white,
            tint: stops,
            textShadow: nil,
            textGlow: stops[1].withAlphaComponent(0.34),
            shade: 0.0
        )
    }
}

private func ayuBadgeFont(size: CGFloat) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: .bold)
    guard let descriptor = base.fontDescriptor.withDesign(.rounded) else {
        return base
    }
    return UIFont(descriptor: descriptor, size: size)
}

private func ayuBadgeLine(_ character: Character, font: UIFont) -> CTLine {
    return CTLineCreateWithAttributedString(NSAttributedString(string: String(character), attributes: [.font: font]))
}

/// Ink width and how far the ink starts to the right of the pen. Placing the pen at `x - bearing` puts the ink on `x`.
private func ayuBadgeInk(_ character: Character, font: UIFont) -> (width: CGFloat, bearing: CGFloat) {
    let bounds = CTLineGetImageBounds(ayuBadgeLine(character, font: font), nil)
    if bounds.width < 0.5 {
        return (font.pointSize * 0.55, 0)
    }
    return (bounds.width, bounds.origin.x)
}

/// The outline of one letter, y up, with the pen at the origin.
private func ayuBadgeOutline(_ character: Character, font: UIFont) -> CGPath {
    let outline = CGMutablePath()
    guard let runs = CTLineGetGlyphRuns(ayuBadgeLine(character, font: font)) as? [CTRun] else {
        return outline
    }
    for run in runs {
        guard let value = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] else {
            continue
        }
        let runFont = unsafeBitCast(value as AnyObject, to: CTFont.self)
        let count = CTRunGetGlyphCount(run)
        if count == 0 {
            continue
        }
        var glyphs = [CGGlyph](repeating: 0, count: count)
        var positions = [CGPoint](repeating: .zero, count: count)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
        CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
        for index in 0 ..< count {
            if let glyph = CTFontCreatePathForGlyph(runFont, glyphs[index], nil) {
                outline.addPath(glyph, transform: CGAffineTransform(translationX: positions[index].x, y: positions[index].y))
            }
        }
    }
    return outline
}

private func ayuBadgeGradient(_ colors: [UIColor]) -> CGGradient? {
    return CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { $0.cgColor } as CFArray, locations: nil)
}

/// The badge of the MAX look: MAX's logo (the file has its blue and violet in it), then the name "max", on a black capsule.
private func ayuGramMaxBadgeImage(size: CGSize) -> UIImage? {
    guard let logoPath = Bundle.main.path(forResource: "AorusMaxLogo", ofType: "png"), let logo = UIImage(contentsOfFile: logoPath), let wordPath = Bundle.main.path(forResource: "AorusMaxWordmark", ofType: "png"), let word = UIImage(contentsOfFile: wordPath), word.size.height > 0.0 else {
        return nil
    }
    let format = UIGraphicsImageRendererFormat.preferred()
    format.opaque = false
    let bounds = CGRect(origin: .zero, size: size)
    let logoSide = bounds.height * 0.62
    let wordHeight = bounds.height * 0.36
    let wordWidth = wordHeight * word.size.width / word.size.height
    let gap = bounds.height * 0.17
    let groupWidth = logoSide + gap + wordWidth
    let originX = (bounds.width - groupWidth) / 2.0
    let logoRect = CGRect(x: originX, y: (bounds.height - logoSide) / 2.0, width: logoSide, height: logoSide)
    let wordRect = CGRect(x: originX + logoSide + gap, y: (bounds.height - wordHeight) / 2.0, width: wordWidth, height: wordHeight)

    return UIGraphicsImageRenderer(size: size, format: format).image { _ in
        UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0).setFill()
        UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height / 2.0).fill()
        logo.draw(in: logoRect)
        word.draw(in: wordRect)
    }
}

/// The badge for an island of the given size, in points. The capsule fills that rect; the wordmark shrinks to fit.
public func ayuGramAppBadgeImage(style: AyuGramAppBadgeSettings.Style, size: CGSize) -> UIImage {
    if AyuGramLook.isMax, let image = ayuGramMaxBadgeImage(size: size) {
        return image
    }
    let palette = ayuBadgePalette(style)
    let format = UIGraphicsImageRendererFormat.preferred()
    format.opaque = false
    return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
        let context = renderer.cgContext
        let bounds = CGRect(origin: .zero, size: size)
        let capsule = UIBezierPath(roundedRect: bounds, cornerRadius: bounds.height / 2.0)

        // Body: base colour, soft lights, a gloss along the top edge and a little weight at the bottom.
        context.saveGState()
        capsule.addClip()
        if palette.fill.count > 1, let gradient = ayuBadgeGradient(palette.fill) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: bounds.midY), end: CGPoint(x: bounds.width, y: bounds.midY), options: [])
        } else {
            (palette.fill.first ?? .black).setFill()
            context.fill(bounds)
        }
        for glow in palette.glows {
            let center = CGPoint(x: bounds.width * glow.x, y: bounds.height * glow.y)
            if let gradient = ayuBadgeGradient([glow.color, glow.color.withAlphaComponent(0)]) {
                context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: bounds.height * glow.radius, options: [])
            }
        }
        if palette.shade > 0, let shade = ayuBadgeGradient([UIColor.black.withAlphaComponent(0), UIColor.black.withAlphaComponent(palette.shade)]) {
            context.drawLinearGradient(shade, start: CGPoint(x: bounds.midX, y: bounds.height * 0.45), end: CGPoint(x: bounds.midX, y: bounds.height), options: [])
        }
        if let gloss = ayuBadgeGradient([UIColor.white.withAlphaComponent(0.24), UIColor.white.withAlphaComponent(0)]) {
            context.drawLinearGradient(gloss, start: CGPoint(x: bounds.midX, y: 0), end: CGPoint(x: bounds.midX, y: bounds.height * 0.55), options: [])
        }
        context.restoreGState()

        // Rim: a one-point line that changes colour along the capsule.
        context.saveGState()
        context.addPath(UIBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: max(0, (bounds.height - 1.0) / 2.0)).cgPath)
        context.setLineWidth(1.0)
        context.replacePathWithStrokedPath()
        context.clip()
        if let rim = ayuBadgeGradient(palette.rim) {
            context.drawLinearGradient(rim, start: CGPoint(x: 0, y: bounds.midY), end: CGPoint(x: bounds.width, y: bounds.midY), options: [])
        }
        context.restoreGState()

        // Layout: logo, a clear gap, name. The group shrinks until it fits and is centred as a whole.
        let sideInset = max(7.0, bounds.height * 0.22)
        let available = max(1, bounds.width - sideInset * 2)
        let letters = Array("AYUGRAM")
        var fontSize = max(8, bounds.height * 0.40)
        var font = ayuBadgeFont(size: fontSize)
        var gap = fontSize * 0.09
        var glyphSide = bounds.height * 0.52
        var logoGap = fontSize * 0.64
        var measured = letters.map { ayuBadgeInk($0, font: font) }
        var wordWidth = measured.reduce(0) { $0 + $1.width } + gap * CGFloat(letters.count - 1)
        while fontSize > 7.2 && glyphSide + logoGap + wordWidth > available {
            fontSize -= 0.3
            font = ayuBadgeFont(size: fontSize)
            gap = fontSize * 0.09
            logoGap = fontSize * 0.64
            glyphSide = fontSize / 0.40 * 0.52
            measured = letters.map { ayuBadgeInk($0, font: font) }
            wordWidth = measured.reduce(0) { $0 + $1.width } + gap * CGFloat(letters.count - 1)
        }

        let groupWidth = glyphSide + logoGap + wordWidth
        var cursor = (bounds.width - groupWidth) / 2.0

        context.saveGState()
        context.setShadow(offset: .zero, blur: glyphSide * 0.55, color: palette.glyphGlow.cgColor)
        ayuGramDrawGlyph(in: CGRect(x: cursor, y: (bounds.height - glyphSide) / 2.0, width: glyphSide, height: glyphSide), foreground: palette.foreground, secondary: palette.secondary)
        context.restoreGState()
        cursor += glyphSide + logoGap

        let baseline = bounds.midY + font.capHeight / 2.0
        let word = CGMutablePath()
        var pen = cursor
        for (index, letter) in letters.enumerated() {
            let transform = CGAffineTransform(translationX: pen - measured[index].bearing, y: baseline).scaledBy(x: 1.0, y: -1.0)
            word.addPath(ayuBadgeOutline(letter, font: font), transform: transform)
            pen += measured[index].width + gap
        }

        context.saveGState()
        if let tint = palette.tint, tint.count > 1, let gradient = ayuBadgeGradient(tint) {
            if let glow = palette.textGlow {
                // The glow is cast by a plain fill underneath, because a shadow does not escape a clip.
                context.saveGState()
                context.setShadow(offset: .zero, blur: max(2.0, fontSize * 0.30), color: glow.cgColor)
                context.addPath(word)
                context.setFillColor(tint[1].cgColor)
                context.fillPath()
                context.restoreGState()
            }
            context.addPath(word)
            context.clip()
            context.drawLinearGradient(gradient, start: CGPoint(x: cursor, y: 0), end: CGPoint(x: cursor + wordWidth, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            if let shadow = palette.textShadow {
                context.setShadow(offset: CGSize(width: 0, height: max(0.5, fontSize * 0.045)), blur: max(1.0, fontSize * 0.10), color: shadow.cgColor)
            }
            context.addPath(word)
            context.setFillColor(palette.text.cgColor)
            context.fillPath()
        }
        context.restoreGState()
    }
}
