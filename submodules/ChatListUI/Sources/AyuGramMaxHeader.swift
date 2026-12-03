import Foundation
import UIKit
import Display
import TelegramPresentationData

private var ayuMaxHeaderImages: [String: UIImage] = [:]
private let ayuMaxHeaderImagesLock = NSLock()

/// The two rounded squares at the right of MAX's chat list header: a grey one with three dots (it opens the menu) and a
/// blue one with a plus (a new chat). They are drawn as MAX draws them, so the bar does not tint them.
func ayuMaxHeaderButtonImage(plus: Bool, theme: PresentationTheme) -> UIImage {
    let dark = theme.overallDarkAppearance
    let accent = theme.rootController.navigationBar.accentTextColor
    var red: CGFloat = 0.0
    var green: CGFloat = 0.0
    var blue: CGFloat = 0.0
    var alpha: CGFloat = 0.0
    accent.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let key = "\(plus)-\(dark)-\(Int(red * 255.0))-\(Int(green * 255.0))-\(Int(blue * 255.0))"

    ayuMaxHeaderImagesLock.lock()
    let cached = ayuMaxHeaderImages[key]
    ayuMaxHeaderImagesLock.unlock()
    if let cached {
        return cached
    }

    let fill: UIColor
    let glyph: UIColor
    if plus {
        fill = accent
        glyph = .white
    } else {
        fill = dark ? UIColor(rgb: 0x2C2E35) : UIColor(rgb: 0xECEDEF)
        glyph = dark ? UIColor(rgb: 0xE9EAEE) : UIColor(rgb: 0x31333A)
    }
    let image = generateImage(CGSize(width: 36.0, height: 36.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        context.setFillColor(fill.cgColor)
        context.addPath(UIBezierPath(roundedRect: CGRect(origin: CGPoint(), size: size), cornerRadius: 11.0).cgPath)
        context.fillPath()

        context.setFillColor(glyph.cgColor)
        context.setStrokeColor(glyph.cgColor)
        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        if plus {
            context.setLineWidth(2.6)
            context.setLineCap(.round)
            context.move(to: CGPoint(x: center.x - 7.0, y: center.y))
            context.addLine(to: CGPoint(x: center.x + 7.0, y: center.y))
            context.move(to: CGPoint(x: center.x, y: center.y - 7.0))
            context.addLine(to: CGPoint(x: center.x, y: center.y + 7.0))
            context.strokePath()
        } else {
            let radius: CGFloat = 2.1
            for offset in [-7.0, 0.0, 7.0] as [CGFloat] {
                context.fillEllipse(in: CGRect(x: center.x + offset - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0))
            }
        }
    })?.withRenderingMode(.alwaysOriginal) ?? UIImage()

    ayuMaxHeaderImagesLock.lock()
    ayuMaxHeaderImages[key] = image
    ayuMaxHeaderImagesLock.unlock()
    return image
}
