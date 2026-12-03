import Foundation
import UIKit

/// How the app's glass looks: the buttons over a chat, the input bar, the tab bar, menus and sheets. It is part of the
/// extra appearance plugin, so it only has an effect while that plugin is on; with the defaults below the glass is drawn
/// exactly the way Telegram draws it. Everything changes live, no restart is needed.
public struct AyuGlassLook: Equatable, Codable {
    public enum Tint: Int, Codable {
        /// The glass as Telegram draws it.
        case none
        /// See-through glass: more of what is behind shows.
        case clear
        /// A colour laid over the glass.
        case color
    }

    public var tint: Tint = .none
    public var tintColor: UInt32 = 0xFFFFFF
    /// How strong the colour is, in percent.
    public var tintAlpha: Int = 40
    /// How round the corners stay, in percent of Telegram's: 100 keeps the capsules, 40 gives modest corners, 10 squares.
    public var roundness: Int = 100
    /// The outline's width in tenths of a point, 0 for none.
    public var outlineWidth: Int = 0
    public var outlineColor: UInt32 = 0xFFFFFF
    /// A second colour: with it the outline's colours run around the shape; without it one light runs along the outline.
    public var outlineColor2: UInt32 = 0
    public var outlineAlpha: Int = 70
    public var dashed: Bool = false
    public var flowing: Bool = false
    /// The size of the glow around the shape in points, 0 for none.
    public var glowSize: Int = 0
    public var glowColor: UInt32 = 0x7B61FF
    public var glowAlpha: Int = 50

    public init() {
    }

    public var isDefault: Bool {
        return self == AyuGlassLook()
    }

    public var hasOutline: Bool {
        return self.outlineWidth > 0
    }

    public var hasGlow: Bool {
        return self.glowSize > 0 && self.glowAlpha > 0
    }
}

public enum AyuGlassLookStore {
    public static let didChange = Notification.Name("AyuGram.GlassLook.didChange")

    private static let key = "ayuGram.look.glass"
    private static let lock = NSLock()
    private static var stored: AyuGlassLook? = nil

    /// What the person chose, whether or not the plugin is on.
    public static var chosen: AyuGlassLook {
        get {
            AyuGlassLookStore.lock.lock()
            defer {
                AyuGlassLookStore.lock.unlock()
            }
            if let stored = AyuGlassLookStore.stored {
                return stored
            }
            var value = AyuGlassLook()
            if let data = UserDefaults.standard.data(forKey: AyuGlassLookStore.key), let decoded = try? JSONDecoder().decode(AyuGlassLook.self, from: data) {
                value = decoded
            }
            AyuGlassLookStore.stored = value
            return value
        }
        set {
            AyuGlassLookStore.lock.lock()
            AyuGlassLookStore.stored = newValue
            AyuGlassLookStore.lock.unlock()
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: AyuGlassLookStore.key)
            }
            NotificationCenter.default.post(name: AyuGlassLookStore.didChange, object: nil)
        }
    }

    /// What is drawn: the choice while the plugin is on and the interface has glass, the plain glass otherwise.
    public static var current: AyuGlassLook {
        if !AyuGramLook.isActive || AyuLegacyUI.isEnabled {
            return AyuGlassLook()
        }
        return AyuGlassLookStore.chosen
    }

    /// The ready-made looks, by the key of their name.
    public static let presets: [(key: String, look: AyuGlassLook)] = {
        var list: [(String, AyuGlassLook)] = []
        list.append(("liquid", AyuGlassLook()))

        var clear = AyuGlassLook()
        clear.tint = .clear
        list.append(("clear", clear))

        var thin = AyuGlassLook()
        thin.tint = .clear
        thin.outlineWidth = 6
        thin.outlineColor = 0xFFFFFF
        thin.outlineAlpha = 62
        list.append(("thin", thin))

        var modest = AyuGlassLook()
        modest.roundness = 42
        list.append(("modest", modest))

        var square = AyuGlassLook()
        square.roundness = 8
        list.append(("square", square))

        var plain = AyuGlassLook()
        plain.tint = .color
        plain.tintColor = 0xFFFFFF
        plain.tintAlpha = 90
        plain.glowSize = 10
        plain.glowColor = 0x000000
        plain.glowAlpha = 28
        list.append(("plain", plain))

        var seam = AyuGlassLook()
        seam.tint = .clear
        seam.outlineWidth = 12
        seam.outlineColor = 0xFFFFFF
        seam.outlineAlpha = 78
        seam.dashed = true
        list.append(("seam", seam))

        var glowing = AyuGlassLook()
        glowing.tint = .clear
        glowing.outlineWidth = 16
        glowing.outlineColor = 0x38E1FF
        glowing.outlineColor2 = 0xFF4FD8
        glowing.outlineAlpha = 100
        glowing.flowing = true
        glowing.glowSize = 14
        glowing.glowColor = 0x8F6BFF
        glowing.glowAlpha = 55
        list.append(("glowing", glowing))
        return list
    }()
}

public extension UIColor {
    /// A colour from 0xRRGGBB and an alpha in percent.
    convenience init(ayuRGB rgb: UInt32, percent: Int) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255.0, green: CGFloat((rgb >> 8) & 0xFF) / 255.0, blue: CGFloat(rgb & 0xFF) / 255.0, alpha: CGFloat(max(0, min(100, percent))) / 100.0)
    }
}
