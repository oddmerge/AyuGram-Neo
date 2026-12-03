import Foundation
import UIKit
import Display

private var ayuMaxServiceImages: [String: UIImage] = [:]
private let ayuMaxServiceImagesLock = NSLock()

private func ayuMaxCached(_ key: String, _ make: () -> UIImage?) -> UIImage? {
    ayuMaxServiceImagesLock.lock()
    let cached = ayuMaxServiceImages[key]
    ayuMaxServiceImagesLock.unlock()
    if let cached {
        return cached
    }
    guard let image = make() else {
        return nil
    }
    ayuMaxServiceImagesLock.lock()
    ayuMaxServiceImages[key] = image
    ayuMaxServiceImagesLock.unlock()
    return image
}

private func ayuMaxRenderer(_ size: CGSize) -> UIGraphicsImageRenderer {
    let format = UIGraphicsImageRendererFormat.preferred()
    format.opaque = false
    return UIGraphicsImageRenderer(size: size, format: format)
}

/// The "госуслуги" mark that MAX shows above its Digital ID row: "гос" in blue, "услуги" in pink, set in a heavy rounded face.
func ayuMaxGosuslugiWordmark() -> UIImage? {
    return ayuMaxCached("gosuslugi") {
        var font = UIFont.systemFont(ofSize: 24.0, weight: .heavy)
        if let descriptor = font.fontDescriptor.withDesign(.rounded) {
            font = UIFont(descriptor: descriptor, size: 24.0)
        }
        let blue = UIColor(red: 0.18, green: 0.50, blue: 0.93, alpha: 1.0)
        let pink = UIColor(red: 0.90, green: 0.10, blue: 0.37, alpha: 1.0)
        let text = NSMutableAttributedString(string: "гос", attributes: [.font: font, .foregroundColor: blue, .kern: -0.3])
        text.append(NSAttributedString(string: "услуги", attributes: [.font: font, .foregroundColor: pink, .kern: -0.3]))
        let bounds = text.boundingRect(with: CGSize(width: 400.0, height: 100.0), options: [.usesLineFragmentOrigin], context: nil)
        let size = CGSize(width: ceil(bounds.width) + 2.0, height: ceil(bounds.height))
        return ayuMaxRenderer(size).image { _ in
            text.draw(at: CGPoint(x: 1.0, y: 0.0))
        }
    }
}

/// The Digital ID mark: a hexagon whose outline goes from blue to red, with a short blue and a long red bar across it.
func ayuMaxDigitalIdIcon() -> UIImage? {
    return ayuMaxCached("digitalId") {
        let size = CGSize(width: 29.0, height: 29.0)
        return ayuMaxRenderer(size).image { renderer in
            let context = renderer.cgContext
            let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            let radius: CGFloat = 12.4
            let hexagon = UIBezierPath()
            for index in 0 ..< 6 {
                let angle = (-90.0 + 60.0 * CGFloat(index)) * .pi / 180.0
                let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if index == 0 {
                    hexagon.move(to: point)
                } else {
                    hexagon.addLine(to: point)
                }
            }
            hexagon.close()
            hexagon.lineJoinStyle = .round
            hexagon.lineWidth = 2.3

            context.saveGState()
            context.addPath(hexagon.cgPath)
            context.setLineWidth(hexagon.lineWidth)
            context.setLineJoin(.round)
            context.replacePathWithStrokedPath()
            context.clip()
            let colors = [UIColor(red: 0.20, green: 0.52, blue: 0.95, alpha: 1.0).cgColor, UIColor(red: 0.91, green: 0.18, blue: 0.38, alpha: 1.0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
                context.drawLinearGradient(gradient, start: CGPoint(x: size.width, y: 0.0), end: CGPoint(x: 0.0, y: size.height), options: [])
            }
            context.restoreGState()

            UIColor(red: 0.20, green: 0.52, blue: 0.95, alpha: 1.0).setFill()
            UIBezierPath(roundedRect: CGRect(x: 7.0, y: 10.6, width: 8.0, height: 2.4), cornerRadius: 1.2).fill()
            UIColor(red: 0.91, green: 0.18, blue: 0.38, alpha: 1.0).setFill()
            UIBezierPath(roundedRect: CGRect(x: 7.0, y: 15.6, width: 15.0, height: 2.6), cornerRadius: 1.3).fill()
        }
    }
}
