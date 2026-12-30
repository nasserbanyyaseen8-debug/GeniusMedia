import Foundation
import AVFoundation

enum MediaPlan: Equatable {
    case passthrough
    case videoMP4
    case audioM4A
    case unsupported
}

struct ProcessedMedia {
    let url: URL
    let didTranscode: Bool
}

enum MediaProcessingError: Error {
    case unsupported
    case missingVideoTrack
    case missingAudioTrack
    case exportSessionUnavailable
    case exportFailed(String)
    case cancelled
    case fileMissing
}

/// Converts direct media files with AVFoundation (MP4 video + M4A audio).
/// MKV/MP3 are passed through untouched when the source already uses that container.
final class MediaProcessor {
    private let queue = DispatchQueue(label: "com.geniusmedia.media-processor", qos: .userInitiated)

    static func plan(sourceExtension: String, mimeType: String?, selection: DownloadSelection) -> MediaPlan {
        guard selection.isValidCombination else { return .unsupported }
        let ext = sourceExtension.lowercased()
        let mime = (mimeType ?? "").lowercased()
        let inspector = LinkInspector.self

        if selection.mode == .audioOnly {
            switch selection.format {
            case .m4a:
                if ext == "m4a" { return .passthrough }
                if inspector.nativeAudioExtensions.contains(ext) || inspector.nativeVideoExtensions.contains(ext) { return .audioM4A }
                return .unsupported
            case .mp3:
                return ext == "mp3" ? .passthrough : .unsupported
            default:
                return .unsupported
            }
        }

        // Video + audio modes
        let sourceIsAudio: Bool = {
            if inspector.nativeAudioExtensions.contains(ext) { return true }
            if mime.hasPrefix("audio/") && !inspector.nativeVideoExtensions.contains(ext) { return true }
            return false
        }()
        if sourceIsAudio { return .unsupported }

        switch selection.format {
        case .mp4:
            if inspector.nativeVideoExtensions.contains(ext) { return .videoMP4 }
            return .unsupported
        case .mkv:
            return ext == "mkv" ? .passthrough : .unsupported
        default:
            return .unsupported
        }
    }

    static func explanationIsDirectPlan(_ plan: MediaPlan) -> Bool {
        plan != .unsupported
    }

    func process(source: URL, sourceExtension: String, selection: DownloadSelection, completion: @escaping (Result<ProcessedMedia, MediaProcessingError>) -> Void) {
        let plan = Self.plan(sourceExtension: sourceExtension, mimeType: nil, selection: selection)
        queue.async {
            guard FileManager.default.fileExists(atPath: source.path) else {
                self.finish(.failure(.fileMissing), completion)
                return
            }
            switch plan {
            case .unsupported:
                self.finish(.failure(.unsupported), completion)
            case .passthrough:
                self.finish(.success(ProcessedMedia(url: source, didTranscode: false)), completion)
            case .videoMP4:
                self.exportVideo(source: source, sourceExtension: sourceExtension, quality: selection.quality, completion: completion)
            case .audioM4A:
                self.exportAudio(source: source, completion: completion)
            }
        }
    }

    private func exportVideo(source: URL, sourceExtension: String, quality: VideoQuality, completion: @escaping (Result<ProcessedMedia, MediaProcessingError>) -> Void) {
        let asset = AVURLAsset(url: source)
        let videoTracks = asset.tracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            finish(.failure(.missingVideoTrack), completion)
            return
        }
        let transformed = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
        // The "p" of a video is its short side, also for portrait clips.
        let sourceHeight = min(abs(transformed.width), abs(transformed.height))
        let targetHeight = quality.maxHeight

        // Already MP4 and the source isn't larger than the requested quality:
        // keep the original stream without upscaling or quality loss.
        if sourceExtension.lowercased() == "mp4" && (sourceHeight <= 0 || sourceHeight <= CGFloat(targetHeight) + 2) {
            finish(.success(ProcessedMedia(url: source, didTranscode: false)), completion)
            return
        }

        let effectiveHeight: Int
        if sourceHeight > 0, targetHeight >= Int(sourceHeight.rounded()) {
            // Never upscale beyond source resolution; choose the closest preset bucket.
            if sourceHeight > 2160 { effectiveHeight = 2160 }
            else if sourceHeight > 1080 { effectiveHeight = 2160 }
            else if sourceHeight > 720 { effectiveHeight = 1080 }
            else if sourceHeight > 480 { effectiveHeight = 720 }
            else { effectiveHeight = 480 }
        } else {
            effectiveHeight = targetHeight
        }

        let preferredPreset: String
        switch effectiveHeight {
        case 2160: preferredPreset = AVAssetExportPreset3840x2160
        case 1080: preferredPreset = AVAssetExportPreset1920x1080
        case 720: preferredPreset = AVAssetExportPreset1280x720
        default: preferredPreset = AVAssetExportPreset640x480
        }

        var session = AVAssetExportSession(asset: asset, presetName: preferredPreset)
        if session == nil || !session!.supportedFileTypes.contains(.mp4) {
            session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality)
        }
        guard let export = session else {
            finish(.failure(.exportSessionUnavailable), completion)
            return
        }
        let outputURL = uniqueOutputURL(extension: "mp4")
        export.outputURL = outputURL
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true

        export.exportAsynchronously { [weak self] in
            guard let self = self else { return }
            switch export.status {
            case .completed:
                self.finish(.success(ProcessedMedia(url: outputURL, didTranscode: true)), completion)
            case .cancelled:
                try? FileManager.default.removeItem(at: outputURL)
                self.finish(.failure(.cancelled), completion)
            default:
                let message = export.error?.localizedDescription ?? "AVAssetExportSession failed"
                try? FileManager.default.removeItem(at: outputURL)
                self.finish(.failure(.exportFailed(message)), completion)
            }
        }
    }

    private func exportAudio(source: URL, completion: @escaping (Result<ProcessedMedia, MediaProcessingError>) -> Void) {
        let asset = AVURLAsset(url: source)
        guard !asset.tracks(withMediaType: .audio).isEmpty else {
            finish(.failure(.missingAudioTrack), completion)
            return
        }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            finish(.failure(.exportSessionUnavailable), completion)
            return
        }
        let outputURL = uniqueOutputURL(extension: "m4a")
        export.outputURL = outputURL
        export.outputFileType = .m4a
        export.shouldOptimizeForNetworkUse = true
        export.exportAsynchronously { [weak self] in
            guard let self = self else { return }
            switch export.status {
            case .completed:
                self.finish(.success(ProcessedMedia(url: outputURL, didTranscode: true)), completion)
            case .cancelled:
                try? FileManager.default.removeItem(at: outputURL)
                self.finish(.failure(.cancelled), completion)
            default:
                let message = export.error?.localizedDescription ?? "AVAssetExportSession failed"
                try? FileManager.default.removeItem(at: outputURL)
                self.finish(.failure(.exportFailed(message)), completion)
            }
        }
    }

    private func uniqueOutputURL(extension ext: String) -> URL {
        StoragePaths.ensureCoreDirectories()
        return StoragePaths.processingDirectory.appendingPathComponent("out-\(UUID().uuidString).\(ext)")
    }

    private func finish(_ result: Result<ProcessedMedia, MediaProcessingError>, _ completion: @escaping (Result<ProcessedMedia, MediaProcessingError>) -> Void) {
        DispatchQueue.main.async { completion(result) }
    }
}
