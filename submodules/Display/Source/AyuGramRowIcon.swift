import UIKit

/// The colours of the row icons, taken from the palette of the system Settings app. It lives here, below every screen,
/// so the stock Telegram lists and the AyuGram pages draw the same tiles.
public enum AyuGramTint {
    case purple, indigo, blue, teal, green, orange, red, pink, gray

    public var color: UIColor {
        switch self {
        case .purple: return UIColor(red: 0.50, green: 0.30, blue: 0.95, alpha: 1.0)
        case .indigo: return UIColor(red: 0.35, green: 0.34, blue: 0.84, alpha: 1.0)
        case .blue: return UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
        case .teal: return UIColor(red: 0.19, green: 0.69, blue: 0.78, alpha: 1.0)
        case .green: return UIColor(red: 0.20, green: 0.78, blue: 0.35, alpha: 1.0)
        case .orange: return UIColor(red: 1.0, green: 0.58, blue: 0.0, alpha: 1.0)
        case .red: return UIColor(red: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
        case .pink: return UIColor(red: 1.0, green: 0.18, blue: 0.33, alpha: 1.0)
        case .gray: return UIColor(red: 0.56, green: 0.56, blue: 0.58, alpha: 1.0)
        }
    }
}

private func ayuMix(_ color: UIColor, with other: UIColor, _ fraction: CGFloat) -> UIColor {
    var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
    var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
    color.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    return UIColor(red: r1 + (r2 - r1) * fraction, green: g1 + (g2 - g1) * fraction, blue: b1 + (b2 - b1) * fraction, alpha: 1.0)
}

/// Rounded, Settings-style icon: a white SF Symbol on a tile that is a little lighter at the top and a little deeper
/// at the bottom, with a hairline of light along its edge. It reads as a small object, not a flat sticker.
public func ayuGramRowIconTile(symbol: String, color: UIColor) -> UIImage {
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { renderer in
        let context = renderer.cgContext
        let rect = CGRect(origin: .zero, size: size)
        let tile = UIBezierPath(roundedRect: rect, cornerRadius: 7.0)
        context.saveGState()
        tile.addClip()
        let top = ayuMix(color, with: .white, 0.20)
        let bottom = ayuMix(color, with: .black, 0.10)
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: 0.0), end: CGPoint(x: 0.0, y: size.height), options: [])
        }
        context.restoreGState()
        UIColor.white.withAlphaComponent(0.16).setStroke()
        let edge = UIBezierPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), cornerRadius: 6.75)
        edge.lineWidth = 0.5
        edge.stroke()

        let configuration = UIImage.SymbolConfiguration(pointSize: 14.0, weight: .semibold)
        guard let glyph = UIImage(systemName: symbol, withConfiguration: configuration)?.withTintColor(.white, renderingMode: .alwaysOriginal) else {
            return
        }
        let fitted = glyph.size.width > 0.0 && glyph.size.height > 0.0 ? min(1.0, min(19.0 / glyph.size.width, 19.0 / glyph.size.height)) : 1.0
        let glyphSize = CGSize(width: glyph.size.width * fitted, height: glyph.size.height * fitted)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0.0, height: 0.6), blur: 1.2, color: UIColor.black.withAlphaComponent(0.18).cgColor)
        glyph.draw(in: CGRect(x: (size.width - glyphSize.width) / 2.0, y: (size.height - glyphSize.height) / 2.0, width: glyphSize.width, height: glyphSize.height))
        context.restoreGState()
    }
}
