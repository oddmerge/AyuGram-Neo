import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import AccountContext
import SaveToCameraRoll
import ConvertOpusToAAC
import UndoUI
import TelegramPresentationData
import SGStrings
import Photos
import DeviceAccess
import PresentationDataUtils

enum AyuGramDisappearingMedia {
    case image(TelegramMediaImage)
    case video(TelegramMediaFile)
    case voice(TelegramMediaFile)
}

func ayuGramDisappearingMedia(_ message: EngineMessage) -> AyuGramDisappearingMedia? {
    let isSecretChat = message.id.peerId.namespace == Namespaces.Peer.SecretChat
    guard isSecretChat || (message.containsSecretMedia && message.id.namespace == Namespaces.Message.Cloud) else {
        return nil
    }
    for media in message.media {
        if let image = media as? TelegramMediaImage, largestImageRepresentation(image.representations) != nil {
            return .image(image)
        }
        if let file = media as? TelegramMediaFile {
            if file.isVoice {
                return .voice(file)
            }
            if file.isVideo || file.isInstantVideo {
                return .video(file)
            }
        }
    }
    return nil
}

func ayuGramDisappearingMediaSaveTitle(_ media: AyuGramDisappearingMedia, strings: PresentationStrings) -> String {
    switch media {
    case .image:
        return strings.Gallery_SaveImage
    case .video:
        return strings.Gallery_SaveVideo
    case .voice:
        return i18n("Ayu.HistorySaveAudio", strings.baseLanguageCode)
    }
}

func ayuGramExpiredMediaForSaving(context: AccountContext, message: EngineRawMessage) -> (path: String, isVideo: Bool)? {
    guard let expired = message.media.first as? TelegramMediaExpiredContent else {
        return nil
    }
    let original = message.ayuArchivedExpiredMedia ?? expired.locallyRetainedMedia
    let resource: TelegramMediaResource
    let isVideo: Bool
    if let image = original as? TelegramMediaImage,
       let representation = largestImageRepresentation(image.representations) {
        resource = representation.resource
        isVideo = false
    } else if let file = original as? TelegramMediaFile {
        resource = file.resource
        isVideo = true
    } else {
        return nil
    }
    if let local = resource as? LocalFileReferenceMediaResource {
        return (local.localFilePath, isVideo)
    }
    guard let path = context.engine.resources.completedResourceStoragePath(id: EngineMediaResource.Id(resource.id)) else {
        return nil
    }
    return (path, isVideo)
}

func ayuGramSaveExpiredMedia(context: AccountContext, path: String, isVideo: Bool, present: @escaping (ViewController) -> Void) {
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let strings = presentationData.strings
    let complete: (Bool) -> Void = { success in
        Queue.mainQueue().async {
            if success {
                let text = isVideo ? strings.Gallery_VideoSaved : strings.Gallery_ImageSaved
                present(UndoOverlayController(presentationData: presentationData, content: .mediaSaved(text: text), elevatedLayout: false, animateInAsReplacement: false, action: { _ in true }))
            } else {
                present(textAlertController(context: context, title: nil, text: i18n("Ayu.ExpiredMediaSaveError", strings.baseLanguageCode), actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]))
            }
        }
    }
    DeviceAccess.authorizeAccess(to: .mediaLibrary(.save), presentationData: presentationData, present: { controller, arguments in
        context.sharedContext.presentGlobalController(controller, arguments)
    }, openSettings: context.sharedContext.applicationBindings.openSettings, { authorized in
        guard authorized else {
            return
        }
        Queue.concurrentDefaultQueue().async {
            guard let lease = context.engine.resources.leaseReadableMediaFile(path: path, fileName: isVideo ? "video.mp4" : "photo.jpg") else {
                complete(false)
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: isVideo ? .video : .photo, fileURL: URL(fileURLWithPath: lease.path), options: nil)
            }, completionHandler: { success, _ in
                withExtendedLifetime(lease) {
                    complete(success)
                }
            })
        }
    })
}

/// Saves disappearing media without opening it, so nothing is reported to the sender:
/// photos and videos go to the photo library, voice messages are shared as M4A.
func ayuGramSaveDisappearingMedia(context: AccountContext, message: EngineMessage, presentOverlay: @escaping (ViewController) -> Void, presentShare: @escaping (UIViewController) -> Void) {
    guard let media = ayuGramDisappearingMedia(message) else {
        return
    }
    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
    let userLocation: MediaResourceUserLocation = .peer(message.id.peerId)
    let saved: (Bool) -> Void = { isVideo in
        Queue.mainQueue().after(0.2) {
            presentOverlay(UndoOverlayController(presentationData: presentationData, content: .mediaSaved(text: isVideo ? presentationData.strings.Gallery_VideoSaved : presentationData.strings.Gallery_ImageSaved), elevatedLayout: false, animateInAsReplacement: false, action: { _ in return true }))
        }
    }
    switch media {
    case let .image(image):
        let _ = (saveToCameraRoll(context: context, userLocation: userLocation, mediaReference: ImageMediaReference.message(message: MessageReference(message._asMessage()), media: image).abstract)
        |> deliverOnMainQueue).startStandalone(completed: {
            saved(false)
        })
    case let .video(file):
        let _ = (saveToCameraRoll(context: context, userLocation: userLocation, mediaReference: FileMediaReference.message(message: MessageReference(message._asMessage()), media: file).abstract)
        |> deliverOnMainQueue).startStandalone(completed: {
            saved(true)
        })
    case let .voice(file):
        let _ = (fetchMediaData(context: context, userLocation: userLocation, mediaReference: FileMediaReference.message(message: MessageReference(message._asMessage()), media: file).abstract)
        |> mapToSignal { state, _ -> Signal<String, NoError> in
            if case let .data(data) = state, data.isComplete {
                return .single(data.path)
            }
            return .complete()
        }
        |> take(1)
        |> mapToSignal { path -> Signal<String, NoError> in
            let temp: () -> String = { NSTemporaryDirectory() + "ayu-voice-\(Int64.random(in: 0 ... Int64.max)).m4a" }
            return convertOpusToAAC(sourcePath: path, allocateTempFile: temp)
            |> map { output -> String in
                return output ?? path
            }
        }
        |> deliverOnMainQueue).startStandalone(next: { path in
            let activity = UIActivityViewController(activityItems: [URL(fileURLWithPath: path)], applicationActivities: nil)
            presentShare(activity)
        })
    }
}
