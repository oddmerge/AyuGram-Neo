import Foundation
import CoreGraphics

/// The AyuGram badge drawn where the Dynamic Island is. The island is a cut-out in the display, so the badge is
/// not visible on the phone itself; it shows up on screenshots and screen recordings.
public enum AyuGramAppBadgeSettings {
    public static let didChange = Notification.Name("AyuGram.AppBadge.didChange")

    public enum Style: String, CaseIterable {
        case black
        case violet
        case aurora

        public var titleKey: String {
            switch self {
            case .black:
                return "Ayu.AppBadge.Style.Black"
            case .violet:
                return "Ayu.AppBadge.Style.Violet"
            case .aurora:
                return "Ayu.AppBadge.Style.Aurora"
            }
        }
    }

    /// The position and size controls run from 0 to 100 and rest in the middle, where the badge matches the island.
    public static let sliderCenter: Int32 = 50

    private static let enabledKey = "ayuGram.appBadge.enabled"
    private static let styleKey = "ayuGram.appBadge.style"
    private static let positionKey = "ayuGram.appBadge.position"
    private static let sizeKey = "ayuGram.appBadge.size"

    public static var isEnabled: Bool {
        get {
            return UserDefaults.standard.object(forKey: AyuGramAppBadgeSettings.enabledKey) as? Bool ?? true
        }
        set {
            AyuGramAppBadgeSettings.store(newValue, forKey: AyuGramAppBadgeSettings.enabledKey)
        }
    }

    public static var style: Style {
        get {
            return UserDefaults.standard.string(forKey: AyuGramAppBadgeSettings.styleKey).flatMap(Style.init(rawValue:)) ?? .black
        }
        set {
            AyuGramAppBadgeSettings.store(newValue.rawValue, forKey: AyuGramAppBadgeSettings.styleKey)
        }
    }

    public static var position: Int32 {
        get {
            return AyuGramAppBadgeSettings.slider(forKey: AyuGramAppBadgeSettings.positionKey)
        }
        set {
            AyuGramAppBadgeSettings.store(Int(max(0, min(100, newValue))), forKey: AyuGramAppBadgeSettings.positionKey)
        }
    }

    public static var size: Int32 {
        get {
            return AyuGramAppBadgeSettings.slider(forKey: AyuGramAppBadgeSettings.sizeKey)
        }
        set {
            AyuGramAppBadgeSettings.store(Int(max(0, min(100, newValue))), forKey: AyuGramAppBadgeSettings.sizeKey)
        }
    }

    /// How far the badge is moved from the island, in points: up to 10 up (negative) or down (positive).
    public static var verticalOffset: CGFloat {
        return CGFloat(AyuGramAppBadgeSettings.position - AyuGramAppBadgeSettings.sliderCenter) / 5.0
    }

    /// The badge size relative to the island: from 85% to 115%.
    public static var sizeScale: CGFloat {
        return 0.85 + 0.30 * CGFloat(AyuGramAppBadgeSettings.size) / 100.0
    }

    private static func slider(forKey key: String) -> Int32 {
        guard let value = UserDefaults.standard.object(forKey: key) as? Int else {
            return AyuGramAppBadgeSettings.sliderCenter
        }
        return Int32(max(0, min(100, value)))
    }

    private static func store(_ value: Any, forKey key: String) {
        UserDefaults.standard.set(value, forKey: key)
        NotificationCenter.default.post(name: AyuGramAppBadgeSettings.didChange, object: nil)
    }
}
