import Foundation
import UIKit
import UniformTypeIdentifiers
import Display
import SwiftSignalKit
import Postbox
import TelegramCore
import TelegramUIPreferences
import AccountContext
import TelegramPresentationData
import SettingsUI
import PresentationDataUtils
import UndoUI
import SGSimpleSettings
import SGStrings

// "Extra appearance": the customisations that are not part of plain AyuGram, as one plugin. The plugin is a small file like
// any other (it asks for the `appearance` permission) and its text lives only in the `plugins` folder of the repository: the
// build copies that file into the app. The work it unlocks is native code that already sits in the app, because iOS cannot
// load code from a plugin, and it stays dormant until the plugin is installed and on. Turning the plugin off, or deleting it,
// puts the app back the way it was. The settings page lives behind the plugin's own row in the plugin list, and the plugin
// can be installed with ayugram://plugin/appearance.

/// The id of the plugin that switches the look on.
public let ayuGramAppearancePackId = "appearance-pack"

/// The plugins that come with the app and can be installed from the plugin list or by a link, read from the files the build
/// copied in, so they install without a network.
public func ayuGramBuiltInPackages() -> [AyuGramPluginPackage] {
    var result: [AyuGramPluginPackage] = []
    for (id, fallbackName) in [(ayuGramAppearancePackId, "Extra appearance"), (ayuGramLarpPackId, "Larp"), (ayuGramAssistantPackId, "AI assistant")] {
        if let path = Bundle.main.path(forResource: id, ofType: "js"), let source = try? String(contentsOfFile: path, encoding: .utf8), !source.isEmpty {
            result.append(AyuGramPluginPackage(info: ayuGramParsePluginSource(source, fallbackName: fallbackName), source: source, files: nil))
        }
    }
    return result
}

public enum AyuGramAppearancePack {
    /// The look follows the plugin: on while the plugin is installed and enabled, off otherwise.
    public static func sync() {
        let on = AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramAppearancePackId && $0.enabled })
        if AyuGramLook.isActive != on {
            AyuGramLook.isActive = on
        }
    }

    public static var isInstalled: Bool {
        return AyuGramPluginManager.shared.plugins.contains(where: { $0.id == ayuGramAppearancePackId })
    }

    // MARK: - What other plugins may read and change

    static let keys = ["font", "squareAvatars", "avatarCorner", "interface"]

    static func value(forKey key: String) -> Any? {
        switch key {
        case "font":
            return AyuGramLook.fontSetting
        case "squareAvatars":
            return AyuGramLook.squareAvatars
        case "avatarCorner":
            return Int(AyuGramLook.avatarCorner)
        case "interface":
            return AyuGramAppearancePack.mode.rawValue
        default:
            return nil
        }
    }

    /// Applies one value from a plugin; false if the key or the value is not understood.
    static func set(key: String, value: Any) -> Bool {
        switch key {
        case "font":
            guard let text = value as? String, !text.isEmpty, text.count < 80 else {
                return false
            }
            AyuGramLook.fontSetting = text
            return true
        case "squareAvatars":
            guard let flag = value as? Bool else {
                return false
            }
            AyuGramLook.squareAvatars = flag
            return true
        case "avatarCorner":
            guard let number = value as? NSNumber else {
                return false
            }
            AyuGramLook.avatarCorner = number.int32Value
            return true
        case "interface":
            guard let text = value as? String, let mode = Mode(rawValue: text), mode == .standard || mode == .classic else {
                return false
            }
            AyuGramAppearancePack.setFlatInterface(mode == .classic)
            return true
        default:
            return false
        }
    }

    // MARK: - The interface

    enum Mode: String {
        case standard
        case classic
        case max
    }

    private static let maxAppliedKey = "ayuGram.look.maxApplied"
    /// A colour set by the MAX look carries this index, so putting the look back removes only what it added.
    private static let maxAccentIndex: Int32 = 9001

    static var mode: Mode {
        if !AyuGramSettings.shared.extra.disableLiquidGlass {
            return .standard
        }
        return UserDefaults.standard.bool(forKey: AyuGramAppearancePack.maxAppliedKey) ? .max : .classic
    }

    private static func setFlatInterface(_ flat: Bool) {
        AyuGramSettings.shared.updateExtra { $0.disableLiquidGlass = flat }
    }

    /// Switches the interface; the stock lists take the change at the next launch, the colours at once.
    static func select(_ mode: Mode, context: AccountContext) {
        AyuGramAppearancePack.setFlatInterface(mode == .classic || mode == .max)
        UserDefaults.standard.set(mode == .max, forKey: AyuGramAppearancePack.maxAppliedKey)
        UserDefaults.standard.removeObject(forKey: "ayuGram.look.v2Applied")
        AyuGramAppearancePack.applyMaxColors(mode == .max, context: context)
    }

    /// MAX's own chat wallpaper, dark or light, stored once under a fixed resource id so applying the look twice does not
    /// pile up copies.
    private static func maxWallpaper(dark: Bool, context: AccountContext) -> TelegramWallpaper? {
        let name = dark ? "AorusMaxWallpaperDark" : "AorusMaxWallpaperLight"
        guard let path = Bundle.main.path(forResource: name, ofType: "jpg"), let data = try? Data(contentsOf: URL(fileURLWithPath: path)), let image = UIImage(data: data) else {
            return nil
        }
        let resource = LocalFileMediaResource(fileId: dark ? 0x4D41585F44524B : 0x4D41585F4C4754)
        context.sharedContext.accountManager.resources.storeResourceData(id: EngineMediaResource.Id(resource.id), data: data, synchronous: true)
        let dimensions = PixelDimensions(width: Int32(image.size.width * image.scale), height: Int32(image.size.height * image.scale))
        let representation = TelegramMediaImageRepresentation(dimensions: dimensions, resource: resource, progressiveSizes: [], immediateThumbnailData: nil, hasVideo: false, isPersonal: false)
        return .image([representation], WallpaperSettings())
    }

    /// The colours of MAX on the standard themes: a blue accent, violet bubbles for your own messages, rounder corners
    /// and MAX's wallpaper; and the way back, which only removes what this added.
    private static func applyMaxColors(_ apply: Bool, context: AccountContext) {
        let references: [PresentationThemeReference] = [.builtin(.day), .builtin(.dayClassic), .builtin(.night), .builtin(.nightAccent)]
        var wallpapers: [Int64: TelegramWallpaper] = [:]
        if apply {
            for reference in references {
                if case let .builtin(builtin) = reference, let wallpaper = AyuGramAppearancePack.maxWallpaper(dark: builtin == .night || builtin == .nightAccent, context: context) {
                    wallpapers[reference.index] = wallpaper
                }
            }
        }
        let _ = updatePresentationThemeSettingsInteractively(accountManager: context.sharedContext.accountManager, { current in
            var accents = current.themeSpecificAccentColors
            var chatWallpapers = current.themeSpecificChatWallpapers
            for reference in references {
                if apply {
                    let dark: Bool
                    if case let .builtin(builtin) = reference {
                        dark = builtin == .night || builtin == .nightAccent
                    } else {
                        dark = false
                    }
                    let accent = PresentationThemeAccentColor(index: AyuGramAppearancePack.maxAccentIndex, baseColor: .custom, accentColor: dark ? 0x3F8CF0 : 0x2D86F0, bubbleColors: [0x6B58D0, 0x6F40AC], wallpaper: nil)
                    accents[reference.index] = accent
                    if let wallpaper = wallpapers[reference.index] {
                        chatWallpapers[coloredThemeIndex(reference: reference, accentColor: accent)] = wallpaper
                    }
                } else if let accent = accents[reference.index], accent.index == AyuGramAppearancePack.maxAccentIndex {
                    chatWallpapers[coloredThemeIndex(reference: reference, accentColor: accent)] = nil
                    accents[reference.index] = nil
                }
            }
            var bubbles = current.chatBubbleSettings
            if apply {
                bubbles.mainRadius = 18
                bubbles.auxiliaryRadius = 6
                bubbles.mergeBubbleCorners = true
            } else if bubbles.mainRadius == 18 && bubbles.auxiliaryRadius == 6 {
                bubbles.mainRadius = PresentationChatBubbleSettings.default.mainRadius
                bubbles.auxiliaryRadius = PresentationChatBubbleSettings.default.auxiliaryRadius
            }
            return current.withUpdatedThemeSpecificAccentColors(accents).withUpdatedThemeSpecificChatWallpapers(chatWallpapers).withUpdatedChatBubbleSettings(bubbles)
        }).startStandalone()
        if apply {
            // MAX has a Calls tab of its own.
            let _ = updateCallListSettingsInteractively(accountManager: context.sharedContext.accountManager, { $0.withUpdatedShowTab(true) }).startStandalone()
        }
    }

    /// Everything back to what Telegram draws.
    static func reset(context: AccountContext) {
        AyuGramAppearancePack.select(.standard, context: context)
        AyuGramLook.fontSetting = "system"
        AyuGramLook.squareAvatars = false
    }
}

// MARK: - Settings

/// Changes the Home Screen icon without the system's "You changed the icon" alert, which would sit on top of the app's own
/// prompts. The alert-free call is a private method of UIApplication; without it, or if it fails, the public call is used.
private func ayuSetAppIcon(_ name: String?, completion: @escaping () -> Void) {
    AyuGramIconSettings.select(name)
    let application = UIApplication.shared
    var finished = false
    let finish = {
        if !finished {
            finished = true
            completion()
        }
    }
    let selector = NSSelectorFromString(["_set", "AlternateIconName:", "completionHandler:"].joined())
    if application.responds(to: selector) {
        typealias Function = @convention(c) (AnyObject, Selector, NSString?, @escaping (NSError?) -> Void) -> Void
        let function = unsafeBitCast(application.method(for: selector), to: Function.self)
        function(application, selector, name as NSString?, { error in
            DispatchQueue.main.async {
                if error != nil {
                    application.setAlternateIconName(name, completionHandler: { _ in finish() })
                } else {
                    finish()
                }
            }
        })
        // The app may be asked to quit right after: do not wait for a completion that never comes.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: finish)
    } else {
        application.setAlternateIconName(name, completionHandler: { _ in finish() })
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: finish)
    }
}

/// MAX's logo on a tile, for the interface row while the MAX look is picked.
private func ayuMaxLogoTile() -> UIImage? {
    guard let path = Bundle.main.path(forResource: "AorusMaxLogo", ofType: "png"), let logo = UIImage(contentsOfFile: path) else {
        return nil
    }
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        let rect = CGRect(origin: .zero, size: size)
        UIColor(red: 0.09, green: 0.094, blue: 0.11, alpha: 1.0).setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: 7.0).fill()
        let side: CGFloat = 21.0
        logo.draw(in: CGRect(x: (size.width - side) / 2.0, y: (size.height - side) / 2.0, width: side, height: side))
    }
}

private func ayuFontTile(_ setting: String) -> UIImage {
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { renderer in
        let context = renderer.cgContext
        let rect = CGRect(origin: .zero, size: size)
        context.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 7.0).addClip()
        let colors = [UIColor(red: 0.52, green: 0.50, blue: 0.62, alpha: 1.0).cgColor, UIColor(red: 0.36, green: 0.34, blue: 0.48, alpha: 1.0).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0.0, y: size.height), options: [])
        }
        context.restoreGState()
        let font = AyuGramLook.font(setting: setting, size: 15.0, weight: .semibold) ?? UIFont.systemFont(ofSize: 15.0, weight: .semibold)
        let text = NSAttributedString(string: "Aa", attributes: [.font: font, .foregroundColor: UIColor.white])
        let bounds = text.boundingRect(with: size, options: [.usesLineFragmentOrigin], context: nil)
        text.draw(at: CGPoint(x: (size.width - bounds.width) / 2.0, y: (size.height - bounds.height) / 2.0))
    }
}

private func ayuFontTitle(_ setting: String, _ e: AyuSettingsEnvironment) -> String {
    if setting == "system" {
        return e.s("Ayu.Look.Font.System")
    }
    if let builtin = AyuGramLook.builtinFonts.first(where: { $0.setting == setting }) {
        return builtin.title
    }
    return setting
}

private final class AyuFontPickerRetainer {
    static var delegate: AyuGramPluginPickerDelegate?
}

/// The page behind the plugin's row in the plugin list.
public func ayuGramAppearancePackController(context: AccountContext) -> ViewController {
    let locale = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
    let title = ayuGramBuiltInPackages().first(where: { $0.info.id == ayuGramAppearancePackId })?.info.displayName(locale) ?? "Extra appearance"
    return ayuSettingsController(context: context, title: title, ayuAppearancePackPage)
}

private func ayuAppearancePackPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let context = e.context
    let mode = AyuGramAppearancePack.mode
    func name(_ mode: AyuGramAppearancePack.Mode) -> String {
        switch mode {
        case .standard:
            return e.s("Ayu.Look.Mode.Standard")
        case .classic:
            return e.s("Ayu.Look.Mode.Classic")
        case .max:
            return e.s("Ayu.Look.Mode.Max")
        }
    }
    /// Switching the interface asks at most one question. MAX comes with its own app icon, so entering it (or leaving it while the
    /// icon is still MAX's) offers the icon inside the same prompt that asks for the restart; nothing stacks on top of anything.
    func choose(_ target: AyuGramAppearancePack.Mode) {
        let wasFlat = AyuLegacyUI.isEnabled
        let wasMax = AyuGramLook.maxPicked
        AyuGramAppearancePack.select(target, context: context)
        e.refresh()
        let needsRestart = (target == .classic || target == .max) != wasFlat || AyuGramLook.needsRestart
        let entersMax = target == .max && !wasMax
        let leavesMax = target != .max && wasMax && (AyuGramIconSettings.selectedName == "MaxIcon" || UIApplication.shared.alternateIconName == "MaxIcon")
        if entersMax {
            ayuGramResetMaxTour()
        }
        guard entersMax || leavesMax else {
            if needsRestart {
                e.askRestart()
            }
            return
        }
        func changeIcon(then: @escaping () -> Void) {
            if entersMax {
                UserDefaults.standard.set(UIApplication.shared.alternateIconName ?? AyuGramIconSettings.selectedName ?? "", forKey: "ayuGram.look.maxPreviousIcon")
                ayuSetAppIcon("MaxIcon", completion: then)
            } else {
                let previous = UserDefaults.standard.string(forKey: "ayuGram.look.maxPreviousIcon") ?? ""
                ayuSetAppIcon(previous.isEmpty || previous == "MaxIcon" ? nil : previous, completion: then)
            }
        }
        let title = entersMax ? e.s("Ayu.Max.Icon.Title") : e.s("Ayu.Max.IconBack.Title")
        var text = entersMax ? e.s("Ayu.Max.Icon.Text") : e.s("Ayu.Max.IconBack.Text")
        var actions: [TextAlertAction] = []
        if needsRestart {
            text += "\n\n" + e.s("Ayu.RestartToApply")
            actions = [
                TextAlertAction(type: .defaultAction, title: entersMax ? e.s("Ayu.Max.Icon.ChangeRestart") : e.s("Ayu.Max.IconBack.ChangeRestart"), action: {
                    changeIcon(then: { exit(0) })
                }),
                TextAlertAction(type: .genericAction, title: e.s("Ayu.Max.Icon.KeepRestart"), action: {
                    exit(0)
                }),
                TextAlertAction(type: .genericAction, title: e.s("Ayu.Later"), action: {})
            ]
        } else {
            actions = [
                TextAlertAction(type: .genericAction, title: e.s("Ayu.Max.Icon.Keep"), action: {}),
                TextAlertAction(type: .defaultAction, title: entersMax ? e.s("Ayu.Max.Icon.Change") : e.s("Ayu.Max.IconBack.Change"), action: {
                    changeIcon(then: {})
                })
            ]
        }
        e.present(textAlertController(context: context, title: title, text: text, actions: actions))
    }

    var sections: [AyuSettingsSection] = []

    // The interface.
    let modes: [AyuGramAppearancePack.Mode] = [.standard, .classic, .max]
    let subtitles: [AyuGramAppearancePack.Mode: String] = [.standard: e.s("Ayu.Look.Mode.StandardSub"), .classic: e.s("Ayu.Look.Mode.ClassicSub"), .max: e.s("Ayu.Look.Mode.MaxSub")]
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Interface"), footer: e.s("Ayu.Look.InterfaceFooter"), [
        .link("interface", mode == .max ? (ayuMaxLogoTile().map { AyuRowIcon.picture($0) } ?? .symbol("rectangle.on.rectangle", .indigo)) : .symbol("rectangle.on.rectangle", .indigo), e.s("Ayu.Look.Interface"), subtitle: subtitles[mode], label: name(mode)) {
            e.choose(options: modes.map { item in
                (title: name(item), selected: item == mode, apply: { choose(item) })
            }, symbols: ["drop.fill", "square.fill", "message.fill"])
        }
    ]))

    // The font.
    let fontSetting = AyuGramLook.fontSetting
    let fontRows: [AyuSettingsRow] = [
        .link("font", .symbol("textformat", .blue), e.s("Ayu.Look.Font"), subtitle: e.s("Ayu.Look.Font.Sub"), label: ayuFontTitle(fontSetting, e)) {
            e.push(ayuSettingsController(context: context, title: e.s("Ayu.Look.Font"), ayuFontPage))
        }
    ]
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Font"), footer: e.s("Ayu.Look.Font.Footer") + (AyuGramLook.needsRestart ? "\n" + e.s("Ayu.RestartPending") : ""), fontRows))

    // The glass.
    let glass = AyuGlassLookStore.chosen
    let glassName = AyuGlassLookStore.presets.first(where: { $0.look == glass }).map { e.s("Ayu.Look.Glass." + $0.key) } ?? e.s("Ayu.Look.Glass.Custom")
    var glassSection = AyuSettingsSection(e.s("Ayu.Look.Glass"), [
        .link("glass", .symbol("circle.hexagongrid.fill", .teal), e.s("Ayu.Look.Glass"), subtitle: e.s("Ayu.Look.Glass.Sub"), label: glassName, enabled: !AyuLegacyUI.isEnabled) {
            e.push(ayuSettingsController(context: context, title: e.s("Ayu.Look.Glass"), ayuGlassPage))
        }
    ])
    if AyuLegacyUI.isEnabled {
        glassSection.footer = e.s("Ayu.Look.Glass.FlatNote")
    }
    sections.append(glassSection)

    // Avatars.
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Avatars"), [
        .toggle("squareAvatars", .symbol("app.fill", .teal), e.s("Ayu.Look.Square"), subtitle: e.s("Ayu.Look.SquareSub"), value: AyuGramLook.squareAvatars) { value in
            AyuGramLook.squareAvatars = value
            e.refresh()
            if AyuGramLook.needsRestart {
                e.askRestart()
            }
        },
        .slider("avatarCorner", e.s("Ayu.Look.Corner"), value: AyuGramLook.avatarCorner * 2, enabled: AyuGramLook.squareAvatars) { value in
            AyuGramLook.avatarCorner = value / 2
        }
    ]))

    // Messages and colours: the stock screens, one tap away from here.
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Bubbles"), [
        .link("colors", .symbol("paintpalette.fill", .pink), e.s("Ayu.Look.Colors"), subtitle: e.s("Ayu.Look.ColorsSub")) {
            e.push(themeSettingsController(context: context))
        }
    ]))

    sections.append(AyuSettingsSection(footer: e.s("Ayu.Look.ResetSub"), [
        .link("reset", .symbol("arrow.counterclockwise", .red), e.s("Ayu.Look.Reset")) {
            let wasFlat = AyuLegacyUI.isEnabled
            AyuGramAppearancePack.reset(context: context)
            e.refresh()
            if wasFlat || AyuGramLook.needsRestart {
                e.askRestart()
            }
        }
    ]))
    return AyuSettingsPage(sections: sections)
}

/// The fonts, each drawn as "Aa" in its own face, then the ones the person added.
private func ayuFontPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let current = AyuGramLook.fontSetting
    func select(_ setting: String) {
        AyuGramLook.fontSetting = setting
        e.refresh()
        if AyuGramLook.needsRestart {
            e.askRestart()
        }
    }
    func row(_ title: String, _ setting: String) -> AyuSettingsRow {
        return .link("font-" + setting, .picture(ayuFontTile(setting)), title, label: current == setting ? "✓" : "") {
            select(setting)
        }
    }
    var sections: [AyuSettingsSection] = []
    sections.append(AyuSettingsSection(footer: e.s("Ayu.Look.Font.Footer"), AyuGramLook.builtinFonts.map { row($0.setting == "system" ? e.s("Ayu.Look.Font.System") : $0.title, $0.setting) }))

    let imported = AyuGramLook.importedFonts
    var mine: [AyuSettingsRow] = imported.map { item in
        .link("mine-" + item.family, .picture(ayuFontTile(item.family)), item.family, label: current == item.family ? "✓" : "") {
            e.choose(options: [
                (title: e.s("Ayu.Look.Font.Use"), selected: current == item.family, apply: { select(item.family) }),
                (title: i18n("Ayu.Look.Font.Delete", e.locale, item.family), selected: false, apply: {
                    AyuGramLook.removeImportedFont(family: item.family)
                    e.refresh()
                })
            ], symbols: ["checkmark.circle", "trash"])
        }
    }
    mine.append(.link("import", .symbol("plus.circle.fill", .green), e.s("Ayu.Look.Font.Import"), subtitle: e.s("Ayu.Look.Font.ImportSub")) {
        var types: [UTType] = [.font]
        for identifier in ["public.truetype-ttf-font", "public.opentype-font", "com.apple.font-suitcase"] {
            if let type = UTType(identifier) {
                types.append(type)
            }
        }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        let delegate = AyuGramPluginPickerDelegate(picked: { url in
            DispatchQueue.main.async {
                if let family = AyuGramLook.importFont(at: url) {
                    select(family)
                } else {
                    e.present(textAlertController(context: e.context, title: nil, text: e.s("Ayu.Look.Font.Bad"), actions: [TextAlertAction(type: .defaultAction, title: e.presentationData.strings.Common_OK, action: {})]))
                }
            }
        })
        delegate.keepAlive = delegate
        AyuFontPickerRetainer.delegate = delegate
        picker.delegate = delegate
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first.map { root in
            var top = root
            while let presented = top.presentedViewController {
                top = presented
            }
            top.present(picker, animated: true)
        }
    })
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Font.Mine"), mine))
    return AyuSettingsPage(sections: sections)
}


// MARK: - The glass

private final class AyuColorPickerDelegate: NSObject, UIColorPickerViewControllerDelegate {
    static var current: AyuColorPickerDelegate?
    let changed: (UInt32) -> Void

    init(changed: @escaping (UInt32) -> Void) {
        self.changed = changed
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        var red: CGFloat = 0.0, green: CGFloat = 0.0, blue: CGFloat = 0.0, alpha: CGFloat = 0.0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.changed((UInt32(red * 255.0 + 0.5) << 16) | (UInt32(green * 255.0 + 0.5) << 8) | UInt32(blue * 255.0 + 0.5))
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        AyuColorPickerDelegate.current = nil
    }
}

private func ayuPresentColorPicker(title: String, current: UInt32, changed: @escaping (UInt32) -> Void) {
    let picker = UIColorPickerViewController()
    picker.title = title
    picker.supportsAlpha = false
    picker.selectedColor = UIColor(ayuRGB: current, percent: 100)
    let delegate = AyuColorPickerDelegate(changed: changed)
    AyuColorPickerDelegate.current = delegate
    picker.delegate = delegate
    guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else {
        return
    }
    var top = root
    while let presented = top.presentedViewController {
        top = presented
    }
    top.present(picker, animated: true)
}

private func ayuColorSwatch(_ rgb: UInt32) -> UIImage {
    let size = CGSize(width: 29.0, height: 29.0)
    return UIGraphicsImageRenderer(size: size).image { _ in
        let rect = CGRect(origin: .zero, size: size)
        let path = UIBezierPath(roundedRect: rect.insetBy(dx: 1.0, dy: 1.0), cornerRadius: 7.0)
        UIColor(ayuRGB: rgb, percent: 100).setFill()
        path.fill()
        UIColor.white.withAlphaComponent(0.5).setStroke()
        path.lineWidth = 1.0
        path.stroke()
    }
}

private func ayuHex(_ rgb: UInt32) -> String {
    return String(format: "#%06X", rgb)
}

/// The glass page: ready-made looks, then every part of a look by hand. Changes show at once on the glass of the page
/// itself (the back button, the bar), because the glass redraws as soon as the look changes.
private func ayuGlassPage(_ e: AyuSettingsEnvironment) -> AyuSettingsPage {
    let look = AyuGlassLookStore.chosen
    func update(_ change: (inout AyuGlassLook) -> Void, refresh: Bool = true) {
        var value = AyuGlassLookStore.chosen
        change(&value)
        AyuGlassLookStore.chosen = value
        if refresh {
            e.refresh()
        }
    }
    let presetSymbols: [String: String] = ["liquid": "drop.fill", "clear": "circle.dotted", "thin": "circle", "modest": "square.on.square", "square": "square.fill", "plain": "capsule.fill", "seam": "scribble", "glowing": "sparkles"]
    var sections: [AyuSettingsSection] = []

    sections.append(AyuSettingsSection(e.s("Ayu.Look.Glass.Ready"), footer: e.s("Ayu.Look.Glass.ReadyFooter"), AyuGlassLookStore.presets.map { preset in
        .link("preset-" + preset.key, .symbol(presetSymbols[preset.key] ?? "circle", preset.key == "liquid" ? .teal : .indigo), e.s("Ayu.Look.Glass." + preset.key), subtitle: e.s("Ayu.Look.Glass." + preset.key + ".Sub"), label: look == preset.look ? "✓" : "") {
            AyuGlassLookStore.chosen = preset.look
            e.refresh()
        }
    }))

    sections.append(AyuSettingsSection(e.s("Ayu.Look.Glass.Shape"), [
        .slider("glass-roundness", e.s("Ayu.Look.Glass.Roundness"), value: Int32(look.roundness)) { value in
            update({ $0.roundness = Int(value) }, refresh: false)
        }
    ]))

    let tintNames: [AyuGlassLook.Tint: String] = [.none: e.s("Ayu.Look.Glass.Tint.None"), .clear: e.s("Ayu.Look.Glass.Tint.Clear"), .color: e.s("Ayu.Look.Glass.Tint.Color")]
    var tintRows: [AyuSettingsRow] = [
        .link("glass-tint", .symbol("paintbrush.pointed.fill", .pink), e.s("Ayu.Look.Glass.Tint"), subtitle: e.s("Ayu.Look.Glass.Tint.Sub"), label: tintNames[look.tint] ?? "") {
            e.choose(options: [AyuGlassLook.Tint.none, .clear, .color].map { item in
                (title: tintNames[item] ?? "", selected: look.tint == item, apply: { update({ $0.tint = item }) })
            }, symbols: ["drop.fill", "circle.dotted", "paintpalette.fill"])
        }
    ]
    if look.tint == .color {
        tintRows.append(.link("glass-tint-color", .picture(ayuColorSwatch(look.tintColor)), e.s("Ayu.Look.Glass.Color"), label: ayuHex(look.tintColor)) {
            ayuPresentColorPicker(title: e.s("Ayu.Look.Glass.Color"), current: look.tintColor, changed: { value in
                update({ $0.tintColor = value })
            })
        })
        tintRows.append(.slider("glass-tint-alpha", e.s("Ayu.Look.Glass.Strength"), value: Int32(look.tintAlpha)) { value in
            update({ $0.tintAlpha = Int(value) }, refresh: false)
        })
    }
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Glass.Tint"), tintRows))

    var outlineRows: [AyuSettingsRow] = [
        .slider("glass-outline-width", e.s("Ayu.Look.Glass.OutlineWidth"), value: Int32(look.outlineWidth * 100 / 40)) { value in
            update({ $0.outlineWidth = Int(value) * 40 / 100 }, refresh: false)
        }
    ]
    if look.hasOutline {
        outlineRows.append(.link("glass-outline-color", .picture(ayuColorSwatch(look.outlineColor)), e.s("Ayu.Look.Glass.Color"), label: ayuHex(look.outlineColor)) {
            ayuPresentColorPicker(title: e.s("Ayu.Look.Glass.Color"), current: look.outlineColor, changed: { value in
                update({ $0.outlineColor = value })
            })
        })
        outlineRows.append(.toggle("glass-outline-flow", .symbol("arrow.triangle.2.circlepath", .purple), e.s("Ayu.Look.Glass.Flow"), subtitle: e.s("Ayu.Look.Glass.Flow.Sub"), value: look.flowing) { value in
            update({ $0.flowing = value })
        })
        if look.flowing {
            outlineRows.append(.link("glass-outline-color2", .picture(ayuColorSwatch(look.outlineColor2 == 0 ? look.outlineColor : look.outlineColor2)), e.s("Ayu.Look.Glass.Color2"), label: look.outlineColor2 == 0 ? e.s("Ayu.Look.Glass.Color2.None") : ayuHex(look.outlineColor2)) {
                ayuPresentColorPicker(title: e.s("Ayu.Look.Glass.Color2"), current: look.outlineColor2 == 0 ? look.outlineColor : look.outlineColor2, changed: { value in
                    update({ $0.outlineColor2 = value == 0 ? 1 : value })
                })
            })
        } else {
            outlineRows.append(.toggle("glass-outline-dashed", .symbol("scribble", .indigo), e.s("Ayu.Look.Glass.Dashed"), value: look.dashed) { value in
                update({ $0.dashed = value })
            })
        }
        outlineRows.append(.slider("glass-outline-alpha", e.s("Ayu.Look.Glass.Strength"), value: Int32(look.outlineAlpha)) { value in
            update({ $0.outlineAlpha = Int(value) }, refresh: false)
        })
    }
    var outlineSection = AyuSettingsSection(e.s("Ayu.Look.Glass.Outline"), outlineRows)
    if look.hasOutline {
        outlineSection.footer = e.s("Ayu.Look.Glass.OutlineFooter")
    }
    sections.append(outlineSection)

    var glowRows: [AyuSettingsRow] = [
        .slider("glass-glow-size", e.s("Ayu.Look.Glass.GlowSize"), value: Int32(look.glowSize * 100 / 24)) { value in
            update({ $0.glowSize = Int(value) * 24 / 100 }, refresh: false)
        }
    ]
    if look.hasGlow {
        glowRows.append(.link("glass-glow-color", .picture(ayuColorSwatch(look.glowColor)), e.s("Ayu.Look.Glass.Color"), label: ayuHex(look.glowColor)) {
            ayuPresentColorPicker(title: e.s("Ayu.Look.Glass.Color"), current: look.glowColor, changed: { value in
                update({ $0.glowColor = value })
            })
        })
        glowRows.append(.slider("glass-glow-alpha", e.s("Ayu.Look.Glass.Strength"), value: Int32(look.glowAlpha)) { value in
            update({ $0.glowAlpha = Int(value) }, refresh: false)
        })
    }
    sections.append(AyuSettingsSection(e.s("Ayu.Look.Glass.Glow"), glowRows))

    sections.append(AyuSettingsSection([
        .link("glass-reset", .symbol("arrow.counterclockwise", .red), e.s("Ayu.Look.Glass.Reset")) {
            AyuGlassLookStore.chosen = AyuGlassLook()
            e.refresh()
        }
    ]))
    return AyuSettingsPage(sections: sections)
}
