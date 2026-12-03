import Foundation
import UIKit
import Display
import SwiftSignalKit
import ComponentFlow
import NavigationBarComponent
import ContextUI
import TelegramPresentationData
import AppBundle
import SGSimpleSettings
import SGStrings

private func ayuGhostPath() -> UIBezierPath {
    let path = UIBezierPath()
    path.move(to: CGPoint(x: 8.4, y: 21.0))
    path.addLine(to: CGPoint(x: 8.4, y: 13.4))
    path.addArc(withCenter: CGPoint(x: 15.0, y: 13.4), radius: 6.6, startAngle: .pi, endAngle: 0.0, clockwise: true)
    path.addLine(to: CGPoint(x: 21.6, y: 21.0))
    for x in [19.4, 15.0, 10.6] as [CGFloat] {
        path.addArc(withCenter: CGPoint(x: x, y: 21.0), radius: 2.2, startAngle: 0.0, endAngle: .pi, clockwise: true)
    }
    path.close()
    path.lineJoinStyle = .round
    path.lineCapStyle = .round
    return path
}

private func ayuGhostEyes() -> [CGRect] {
    return [
        CGRect(x: 11.8, y: 12.2, width: 2.4, height: 3.6),
        CGRect(x: 16.2, y: 12.2, width: 2.4, height: 3.6)
    ]
}

private let ayuGhostIconOff: UIImage? = {
    let image = generateImage(CGSize(width: 30.0, height: 30.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        context.setStrokeColor(UIColor.black.cgColor)
        context.setFillColor(UIColor.black.cgColor)
        context.setLineWidth(1.66)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.addPath(ayuGhostPath().cgPath)
        context.strokePath()
        for eye in ayuGhostEyes() {
            context.fillEllipse(in: eye)
        }
    })
    return image?.withRenderingMode(.alwaysTemplate)
}()

private let ayuGhostIconOn: UIImage? = {
    let image = generateImage(CGSize(width: 30.0, height: 30.0), rotatedContext: { size, context in
        context.clear(CGRect(origin: .zero, size: size))
        context.setStrokeColor(UIColor.black.cgColor)
        context.setFillColor(UIColor.black.cgColor)
        context.setLineWidth(1.66)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.addPath(ayuGhostPath().cgPath)
        context.drawPath(using: .fillStroke)
        context.setBlendMode(.clear)
        for eye in ayuGhostEyes() {
            context.fillEllipse(in: eye)
        }
    })
    return image?.withRenderingMode(.alwaysTemplate)
}()

public func ayuGramGhostButtonIcon(enabled: Bool) -> UIImage {
    return (enabled ? ayuGhostIconOn : ayuGhostIconOff) ?? UIImage()
}

public func ayuGramGhostModeSignal() -> Signal<Bool, NoError> {
    return Signal { subscriber in
        subscriber.putNext(AyuGramSettings.shared.snapshot.ghostMode)
        let observer = NotificationCenter.default.addObserver(forName: AyuGramSettings.didChange, object: nil, queue: .main) { _ in
            subscriber.putNext(AyuGramSettings.shared.snapshot.ghostMode)
        }
        return ActionDisposable {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    |> distinctUntilChanged
}

/// Turns ghost mode over and returns the toast text for the new state.
public func ayuGramToggleGhostMode(locale: String) -> String {
    let enabled = !AyuGramSettings.shared.snapshot.ghostMode
    AyuGramSettings.shared.setGhostMode(enabled)
    return i18n(enabled ? "Ayu.GhostEnabledToast" : "Ayu.GhostDisabledToast", locale)
}

/// The header button. Absent in the MAX header, which keeps the switch in its menu.
public func ayuGramGhostHeaderButton(enabled: Bool, toggle: @escaping () -> Void, menu: @escaping (UIView, ContextGesture?) -> Void) -> NavigationBarComponent.Button? {
    guard !AyuGramLook.isMax else {
        return nil
    }
    return NavigationBarComponent.Button(
        id: "ayuGhost",
        content: .image(ayuGramGhostButtonIcon(enabled: enabled)),
        action: { _ in
            toggle()
        },
        contextAction: menu
    )
}

public func ayuGramPresentGhostMenu(controller: ViewController, presentationData: PresentationData, sourceView: UIView, gesture: ContextGesture?) {
    let locale = presentationData.strings.baseLanguageCode
    let checkIcon: (Bool) -> (PresentationTheme) -> UIImage? = { checked in
        return { theme in
            return generateTintedImage(image: UIImage(bundleImageName: "Chat/Context Menu/Check"), color: checked ? theme.contextMenu.primaryColor : .clear)
        }
    }
    func makeItems() -> [ContextMenuItem] {
        let settings = AyuGramSettings.shared.snapshot
        let ghost = settings.ghostMode
        var items: [ContextMenuItem] = []
        items.append(.action(ContextMenuActionItem(text: i18n("Ayu.Ghost", locale), icon: checkIcon(ghost), iconPosition: .left, action: { c, _ in
            AyuGramSettings.shared.setGhostMode(!ghost)
            c?.setItems(.single(ContextController.Items(id: AnyHashable("ayuGhost"), content: .list(makeItems()))), minHeight: nil, animated: true)
        }, accessibilityIsSelected: ghost)))
        items.append(.separator)
        let options: [(String, Bool, WritableKeyPath<AyuGramPrivacySettings, Bool>)] = [
            ("Ayu.HideRead", settings.suppressRead, \.antiRead),
            ("Ayu.HideOnline", settings.suppressOnline, \.antiOnline),
            ("Ayu.HideTyping", settings.suppressTyping, \.antiTyping),
            ("Ayu.HideRecording", settings.suppressRecording, \.antiRecording),
            ("Ayu.HideUploading", settings.suppressUploading, \.antiUploading),
            ("Ayu.HideStories", settings.suppressStoryViews, \.storyPrivacy)
        ]
        for (key, value, keyPath) in options {
            if ghost {
                items.append(.action(ContextMenuActionItem(text: i18n(key, locale), textColor: .disabled, icon: checkIcon(value), iconPosition: .left, action: { _, _ in }, accessibilityIsSelected: value)))
            } else {
                items.append(.action(ContextMenuActionItem(text: i18n(key, locale), icon: checkIcon(value), iconPosition: .left, action: { c, _ in
                    AyuGramSettings.shared.update { $0[keyPath: keyPath] = !value }
                    c?.setItems(.single(ContextController.Items(id: AnyHashable("ayuGhost"), content: .list(makeItems()))), minHeight: nil, animated: true)
                }, accessibilityIsSelected: value)))
            }
        }
        return items
    }
    let contextController = makeContextController(presentationData: presentationData, source: .reference(HeaderContextReferenceContentSource(controller: controller, sourceView: sourceView)), items: .single(ContextController.Items(id: AnyHashable("ayuGhost"), content: .list(makeItems()))), gesture: gesture)
    controller.presentInGlobalOverlay(contextController)
}
