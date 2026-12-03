import Foundation
import UIKit
import CoreText

/// The look that the "Extra appearance" plugin asks for. All of it is switched off while the plugin is off, so the app
/// looks exactly as AyuGram does without it. The font and the shape of avatars are read once, when the app starts: they
/// shape every screen as it is built, so a change takes effect after a restart. The values live in the user defaults, so
/// the lowest layers can read them without knowing anything about plugins.
public enum AyuGramLook {
    public static let didChange = Notification.Name("AyuGram.Look.didChange")

    private enum Key {
        static let active = "ayuGram.look.active"
        static let font = "ayuGram.look.font"
        static let squareAvatars = "ayuGram.look.squareAvatars"
        static let avatarCorner = "ayuGram.look.avatarCorner"
        static let max = "ayuGram.look.maxApplied"
        static let importedFonts = "ayuGram.look.importedFonts"
    }

    /// The font settings the person can pick without importing anything: the system font in its designs and a few
    /// families that ship with iOS and cover Cyrillic.
    public static let builtinFonts: [(title: String, setting: String)] = [
        ("System", "system"),
        ("Rounded", "design:rounded"),
        ("Serif", "design:serif"),
        ("Monospaced", "design:monospaced"),
        ("Helvetica Neue", "Helvetica Neue"),
        ("Avenir Next", "Avenir Next"),
        ("Georgia", "Georgia"),
        ("Times New Roman", "Times New Roman"),
        ("Verdana", "Verdana"),
        ("Trebuchet MS", "Trebuchet MS"),
        ("Courier New", "Courier New")
    ]

    /// What this run uses. Read once, together with the fonts the person imported, which have to be registered before
    /// the first screen is drawn.
    private struct Launch {
        let font: String?
        let squareAvatars: Bool
        let cornerFraction: CGFloat
        let maxInterface: Bool

        init() {
            let defaults = UserDefaults.standard
            AyuGramLook.registerImportedFonts()
            let active = defaults.bool(forKey: Key.active)
            if active, let setting = defaults.string(forKey: Key.font), setting != "system", !setting.isEmpty {
                self.font = setting
            } else {
                self.font = nil
            }
            self.squareAvatars = active && defaults.bool(forKey: Key.squareAvatars)
            self.maxInterface = active && defaults.bool(forKey: Key.max)
            let corner = defaults.object(forKey: Key.avatarCorner) as? Int ?? 18
            self.cornerFraction = CGFloat(max(0, min(50, corner))) / 100.0
        }
    }

    private static let launch = Launch()

    private static let activeLock = NSLock()
    private static var activeValue: Bool = UserDefaults.standard.bool(forKey: Key.active)

    /// Whether the plugin is installed and on. Read often (every piece of glass asks), so it is kept in memory.
    public static var isActive: Bool {
        get {
            AyuGramLook.activeLock.lock()
            defer {
                AyuGramLook.activeLock.unlock()
            }
            return AyuGramLook.activeValue
        }
        set {
            AyuGramLook.activeLock.lock()
            AyuGramLook.activeValue = newValue
            AyuGramLook.activeLock.unlock()
            UserDefaults.standard.set(newValue, forKey: Key.active)
            NotificationCenter.default.post(name: AyuGramLook.didChange, object: nil)
        }
    }

    /// The font the person picked, whether or not it is in use yet: "system", "design:rounded" and so on, or a family.
    public static var fontSetting: String {
        get {
            return UserDefaults.standard.string(forKey: Key.font) ?? "system"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Key.font)
            NotificationCenter.default.post(name: AyuGramLook.didChange, object: nil)
        }
    }

    public static var squareAvatars: Bool {
        get {
            return UserDefaults.standard.bool(forKey: Key.squareAvatars)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Key.squareAvatars)
            NotificationCenter.default.post(name: AyuGramLook.didChange, object: nil)
        }
    }

    /// How round the corners of a square avatar are, in percent of its side: from 0 (sharp) to 50 (a circle).
    public static var avatarCorner: Int32 {
        get {
            return Int32(UserDefaults.standard.object(forKey: Key.avatarCorner) as? Int ?? 18)
        }
        set {
            UserDefaults.standard.set(Int(max(0, min(50, newValue))), forKey: Key.avatarCorner)
            NotificationCenter.default.post(name: AyuGramLook.didChange, object: nil)
        }
    }

    /// Whether the MAX look is on in this run: its tabs, sounds, strings and colours are read while screens are built, so
    /// turning it on or off takes a restart.
    public static var isMax: Bool {
        return AyuGramLook.launch.maxInterface
    }

    /// Whether the person has picked the MAX look (it may not be in use yet).
    public static var maxPicked: Bool {
        return AyuGramLook.isActive && UserDefaults.standard.bool(forKey: Key.max)
    }

    /// Whether what the person picked is what this run uses already; when it is not, a restart is due.
    public static var needsRestart: Bool {
        if AyuGramLook.maxPicked != AyuGramLook.launch.maxInterface {
            return true
        }
        let active = AyuGramLook.isActive
        let font = active && AyuGramLook.fontSetting != "system" ? AyuGramLook.fontSetting : nil
        if font != AyuGramLook.launch.font {
            return true
        }
        let square = active && AyuGramLook.squareAvatars
        if square != AyuGramLook.launch.squareAvatars {
            return true
        }
        return square && abs(CGFloat(AyuGramLook.avatarCorner) / 100.0 - AyuGramLook.launch.cornerFraction) > 0.001
    }

    /// The share of its side by which an avatar drawn as a rounded square rounds its corners.
    public static var avatarCornerFraction: CGFloat {
        return AyuGramLook.launch.squareAvatars ? AyuGramLook.launch.cornerFraction : 0.25
    }

    public static var usesSquareAvatars: Bool {
        return AyuGramLook.launch.squareAvatars
    }

    // MARK: - Fonts

    private static let fontLock = NSLock()
    private static var fontCache: [String: UIFont] = [:]

    /// The font of this run for a size, weight and slant, or nil when the system font is in use. This is the one place
    /// that `Font` asks, so every screen that sets its text through `Font` follows the choice.
    static func font(size: CGFloat, weight: UIFont.Weight, italic: Bool) -> UIFont? {
        guard let setting = AyuGramLook.launch.font else {
            return nil
        }
        let key = "\(size)|\(weight.rawValue)|\(italic)"
        AyuGramLook.fontLock.lock()
        let cached = AyuGramLook.fontCache[key]
        AyuGramLook.fontLock.unlock()
        if let cached {
            return cached
        }
        guard let font = AyuGramLook.font(setting: setting, size: size, weight: weight, italic: italic) else {
            return nil
        }
        AyuGramLook.fontLock.lock()
        AyuGramLook.fontCache[key] = font
        AyuGramLook.fontLock.unlock()
        return font
    }

    /// A font for any setting, used for the previews in the settings and by `font(size:weight:italic:)`.
    public static func font(setting: String, size: CGFloat, weight: UIFont.Weight = .regular, italic: Bool = false) -> UIFont? {
        if setting == "system" || setting.isEmpty {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            if italic, let descriptor = base.fontDescriptor.withSymbolicTraits(.traitItalic) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return base
        }
        if setting.hasPrefix("design:") {
            let design: UIFontDescriptor.SystemDesign
            switch setting {
            case "design:rounded":
                design = .rounded
            case "design:serif":
                design = .serif
            case "design:monospaced":
                design = .monospaced
            default:
                return nil
            }
            var descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(design)
            if italic, let slanted = descriptor?.withSymbolicTraits([.traitItalic]) {
                descriptor = slanted
            }
            return descriptor.map { UIFont(descriptor: $0, size: size) }
        }
        var traits: [UIFontDescriptor.TraitKey: Any] = [.weight: weight]
        if italic {
            traits[.symbolic] = UIFontDescriptor.SymbolicTraits.traitItalic.rawValue
        }
        let descriptor = UIFontDescriptor(fontAttributes: [.family: setting, .traits: traits])
        let font = UIFont(descriptor: descriptor, size: size)
        // A family that is not there would come back as some other font; the system font is better than that.
        return font.familyName.caseInsensitiveCompare(setting) == .orderedSame ? font : nil
    }

    // MARK: - Imported fonts

    private static var fontsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("ayugram-fonts", isDirectory: true)
    }

    /// The fonts the person added from files: the file name in the app's folder and the family it declares.
    public static var importedFonts: [(file: String, family: String)] {
        let list = UserDefaults.standard.array(forKey: Key.importedFonts) as? [[String: String]] ?? []
        return list.compactMap { item in
            if let file = item["file"], let family = item["family"] {
                return (file, family)
            }
            return nil
        }
    }

    fileprivate static func registerImportedFonts() {
        for item in AyuGramLook.importedFonts {
            let url = AyuGramLook.fontsDirectory.appendingPathComponent(item.file)
            if FileManager.default.fileExists(atPath: url.path) {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    /// Copies a font file into the app, registers it and returns the family it declares, or nil if the file is not a
    /// font. Files of the types the system can load (TrueType and OpenType) work.
    public static func importFont(at url: URL) -> String? {
        let directory = AyuGramLook.fontsDirectory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString.prefix(8) + "-" + url.lastPathComponent
        let target = directory.appendingPathComponent(String(name))
        guard (try? FileManager.default.copyItem(at: url, to: target)) != nil else {
            return nil
        }
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(target as CFURL) as? [CTFontDescriptor], let first = descriptors.first, let family = CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String else {
            try? FileManager.default.removeItem(at: target)
            return nil
        }
        CTFontManagerRegisterFontsForURL(target as CFURL, .process, nil)
        var list = UserDefaults.standard.array(forKey: Key.importedFonts) as? [[String: String]] ?? []
        if !list.contains(where: { $0["family"] == family }) {
            list.append(["file": String(name), "family": family])
            UserDefaults.standard.set(list, forKey: Key.importedFonts)
        } else {
            try? FileManager.default.removeItem(at: target)
        }
        return family
    }

    public static func removeImportedFont(family: String) {
        var list = UserDefaults.standard.array(forKey: Key.importedFonts) as? [[String: String]] ?? []
        for item in list where item["family"] == family {
            if let file = item["file"] {
                try? FileManager.default.removeItem(at: AyuGramLook.fontsDirectory.appendingPathComponent(file))
            }
        }
        list.removeAll(where: { $0["family"] == family })
        UserDefaults.standard.set(list, forKey: Key.importedFonts)
        if AyuGramLook.fontSetting == family {
            AyuGramLook.fontSetting = "system"
        }
    }
}

// MARK: - The MAX look

public extension AyuGramLook {
    /// The animated tab icons of MAX in place of Telegram's.
    static func maxTabAnimationName(_ name: String) -> String {
        if !AyuGramLook.isMax {
            return name
        }
        switch name {
        case "TabChats":
            return "AorusMaxTabChats"
        case "TabCalls":
            return "AorusMaxTabCalls"
        case "TabContacts":
            return "AorusMaxTabContacts"
        case "TabSettings":
            return "AorusMaxTabProfile"
        default:
            return name
        }
    }

    /// The words MAX uses where Telegram uses others: Favorites, Privacy, Notifications, Help, Folders, Memory and the like.
    private static let maxStringsRussian: [String: String] = [
        "DialogList.SavedMessages": "Избранное",
        "Settings.SavedMessages": "Избранное",
        "Settings.PrivacySettings": "Приватность",
        "Settings.NotificationsAndSounds": "Уведомления",
        "Settings.Support": "Помощь",
        "Settings.ChatFolders": "Папки",
        "Settings.ChatSettings": "Память",
        "Settings.PowerSaving": "Экономия батареи и сети",
        "Settings.AppLanguage": "Язык приложения"
    ]

    private static let maxStringsEnglish: [String: String] = [
        "DialogList.SavedMessages": "Favorites",
        "Settings.SavedMessages": "Favorites",
        "Settings.PrivacySettings": "Privacy",
        "Settings.NotificationsAndSounds": "Notifications",
        "Settings.Support": "Help",
        "Settings.ChatFolders": "Folders",
        "Settings.ChatSettings": "Memory",
        "Settings.PowerSaving": "Battery and network saving",
        "Settings.AppLanguage": "App language"
    ]

    /// A language's strings with MAX's wording laid over them. Only Russian and English are changed.
    static func maxOverriding(_ dict: [String: String], languageCode: String) -> [String: String] {
        if !AyuGramLook.isMax {
            return dict
        }
        let table: [String: String]
        if languageCode.hasPrefix("ru") {
            table = AyuGramLook.maxStringsRussian
        } else if languageCode.hasPrefix("en") {
            table = AyuGramLook.maxStringsEnglish
        } else {
            return dict
        }
        var result = dict
        for (key, value) in table where result[key] != nil {
            result[key] = value
        }
        return result
    }
}
