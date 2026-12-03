import Foundation
import UIKit
import PhotosUI
import AVFoundation
import ImageIO
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import PresentationDataUtils
import OverlayStatusController
import AyuGramProfileExtras

// "Larp": the photo or video behind a profile's header. It is picked in the gallery and a small copy is kept in the app's files
// (a photo as a JPEG of at most 1600 pixels, a video as a 720p MP4 of at most 15 seconds, without sound), so the profile screen
// never reads the gallery and the copy stays when the original is deleted.

private let ayuLarpBackgroundMaxPixels = 1600
private let ayuLarpBackgroundMaxSeconds = 15.0

private typealias AyuLarpPreparedMedia = (width: Int, height: Int, duration: Double?)

/// Picks a photo or a video with the system picker (it needs no access to the gallery) and keeps a copy of it for the profile.
/// The picker does not hold its delegate, so the delegate holds itself until the picker answers.
private final class AyuLarpBackgroundPicker: NSObject, PHPickerViewControllerDelegate {
    private let context: AccountContext
    private let rawId: Int64
    private let done: (Bool) -> Void
    private var selfReference: AyuLarpBackgroundPicker?

    init(context: AccountContext, rawId: Int64, done: @escaping (Bool) -> Void) {
        self.context = context
        self.rawId = rawId
        self.done = done
        super.init()
    }

    func present() {
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        if presentationData.theme.overallDarkAppearance {
            picker.overrideUserInterfaceStyle = .dark
        }
        self.selfReference = self
        self.context.sharedContext.mainWindow?.presentNative(picker)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true, completion: nil)
        guard let provider = results.first?.itemProvider else {
            // Cancelled.
            self.selfReference = nil
            return
        }
        let isVideo = provider.hasItemConformingToTypeIdentifier("public.movie")
        guard isVideo || provider.hasItemConformingToTypeIdentifier("public.image") else {
            self.finish(false)
            return
        }
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        let progress = OverlayStatusController(theme: presentationData.theme, type: .loading(cancelled: nil))
        self.context.sharedContext.mainWindow?.present(progress, on: .root)
        let rawId = self.rawId
        let destination = AyuGramLarp.newBackgroundFile(rawId: rawId, isVideo: isVideo)
        let _ = provider.loadFileRepresentation(forTypeIdentifier: isVideo ? "public.movie" : "public.image", completionHandler: { [weak self] url, _ in
            // The file belongs to the picker and is gone when this handler returns, so the copy is made here.
            let prepared: AyuLarpPreparedMedia?
            if let url {
                prepared = isVideo ? ayuLarpPrepareVideo(source: url, destination: destination) : ayuLarpPreparePhoto(source: url, destination: destination)
            } else {
                prepared = nil
            }
            DispatchQueue.main.async {
                progress.dismiss()
                if let prepared {
                    AyuGramLarp.setBackground(file: destination, isVideo: isVideo, width: prepared.width, height: prepared.height, duration: prepared.duration, rawId: rawId)
                } else {
                    try? FileManager.default.removeItem(at: destination)
                }
                self?.finish(prepared != nil)
            }
        })
    }

    private func finish(_ success: Bool) {
        self.selfReference = nil
        self.done(success)
    }
}

/// A photo as a JPEG of at most `ayuLarpBackgroundMaxPixels` on its long side, turned upright.
private func ayuLarpPreparePhoto(source: URL, destination: URL) -> AyuLarpPreparedMedia? {
    guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil) else {
        return nil
    }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: ayuLarpBackgroundMaxPixels,
        kCGImageSourceShouldCacheImmediately: true
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary), let output = CGImageDestinationCreateWithURL(destination as CFURL, "public.jpeg" as CFString, 1, nil) else {
        return nil
    }
    CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(output) else {
        return nil
    }
    return (image.width, image.height, nil)
}

/// The first seconds of a video as a 720p MP4 without sound. Blocks until the export is done, so it runs off the main queue.
private func ayuLarpPrepareVideo(source: URL, destination: URL) -> AyuLarpPreparedMedia? {
    let asset = AVURLAsset(url: source)
    guard let sourceTrack = asset.tracks(withMediaType: .video).first else {
        return nil
    }
    let available = CMTimeGetSeconds(sourceTrack.timeRange.duration)
    guard available.isFinite, available > 0.0 else {
        return nil
    }
    let seconds = min(available, ayuLarpBackgroundMaxSeconds)
    // Only the picture is kept: the header plays without sound.
    let composition = AVMutableComposition()
    guard let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
        return nil
    }
    do {
        try track.insertTimeRange(CMTimeRange(start: sourceTrack.timeRange.start, duration: CMTime(seconds: seconds, preferredTimescale: 600)), of: sourceTrack, at: .zero)
    } catch {
        return nil
    }
    track.preferredTransform = sourceTrack.preferredTransform
    guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset1280x720) else {
        return nil
    }
    session.outputURL = destination
    session.outputFileType = .mp4
    let semaphore = DispatchSemaphore(value: 0)
    session.exportAsynchronously {
        semaphore.signal()
    }
    if semaphore.wait(timeout: .now() + 120.0) == .timedOut {
        session.cancelExport()
        return nil
    }
    guard session.status == .completed else {
        return nil
    }
    let size = sourceTrack.naturalSize.applying(sourceTrack.preferredTransform)
    return (Int(abs(size.width)), Int(abs(size.height)), seconds)
}

/// Opens the gallery for the profile's background. `done` says whether a copy was kept; nothing is said when the pick is cancelled.
func ayuLarpPickBackground(_ e: AyuSettingsEnvironment, rawId: Int64, done: @escaping (Bool) -> Void) {
    AyuLarpBackgroundPicker(context: e.context, rawId: rawId, done: done).present()
}
