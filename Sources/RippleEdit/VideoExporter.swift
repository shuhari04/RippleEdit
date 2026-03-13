import AVFoundation
import AppKit
import CoreImage

enum VideoExporter {
    static func export(
        sourceURL: URL,
        destinationURL: URL,
        annotations: [RippleAnnotation]
    ) async throws {
        let asset = AVURLAsset(url: sourceURL)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw ExportError.noVideoTrack
        }

        let composition = AVMutableComposition()
        guard
            let compositionVideoTrack = composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        else {
            throw ExportError.cannotCreateComposition
        }

        let duration = try await asset.load(.duration)
        try compositionVideoTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: duration),
            of: videoTrack,
            at: .zero
        )
        compositionVideoTrack.preferredTransform = try await videoTrack.load(.preferredTransform)

        if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first,
           let compositionAudioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
            try? compositionAudioTrack.insertTimeRange(
                CMTimeRange(start: .zero, duration: duration),
                of: audioTrack,
                at: .zero
            )
        }

        let naturalSize = try await videoTrack.load(.naturalSize)
        let transform = try await videoTrack.load(.preferredTransform)
        let renderSize = normalizedRenderSize(naturalSize: naturalSize, transform: transform)

        let videoComposition = AVMutableVideoComposition(asset: composition) { request in
            autoreleasepool {
                let source = request.sourceImage.clampedToExtent()
                let seconds = request.compositionTime.seconds
                if let overlay = RippleRenderer.ciOverlayImage(
                    renderSize: renderSize,
                    currentTime: seconds,
                    annotations: annotations
                ) {
                    let composited = overlay.composited(over: source).cropped(to: source.extent)
                    request.finish(with: composited, context: nil)
                } else {
                    request.finish(with: source.cropped(to: source.extent), context: nil)
                }
            }
        }
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 60)

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.cannotCreateExportSession
        }

        exportSession.outputURL = destinationURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.videoComposition = videoComposition

        await exportSession.export()
        if let error = exportSession.error {
            throw error
        }
    }

    private static func normalizedRenderSize(naturalSize: CGSize, transform: CGAffineTransform) -> CGSize {
        let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
        return CGSize(width: abs(rect.width), height: abs(rect.height))
    }
}

enum ExportError: Error, LocalizedError {
    case noVideoTrack
    case cannotCreateComposition
    case cannotCreateExportSession

    var errorDescription: String? {
        switch self {
        case .noVideoTrack:
            return "The selected file does not contain a video track."
        case .cannotCreateComposition:
            return "Unable to create an export composition."
        case .cannotCreateExportSession:
            return "Unable to create an export session."
        }
    }
}
