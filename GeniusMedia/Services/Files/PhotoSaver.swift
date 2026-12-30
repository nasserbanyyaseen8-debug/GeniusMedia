import Foundation
import Photos
import UIKit

enum PhotoSaveError: Error, Equatable {
    case unsupported
    case denied
    case failed(String)
}

/// Saves videos and images into the user's Photos library (add-only permission).
enum PhotoSaver {
    static func saveToPhotos(url: URL, completion: @escaping (Result<Void, PhotoSaveError>) -> Void) {
        let ext = url.pathExtension.lowercased()
        let isVideo = ["mp4", "mov", "m4v", "3gp"].contains(ext) // Photos rejects MKV, AVI, WebM…
        let isImage = FileCategory.detect(extension: ext) == .image
        guard isVideo || isImage else {
            DispatchQueue.main.async { completion(.failure(.unsupported)) }
            return
        }
        let finish: (Result<Void, PhotoSaveError>) -> Void = { result in
            DispatchQueue.main.async { completion(result) }
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                finish(.failure(.denied))
                return
            }
            PHPhotoLibrary.shared().performChanges({
                if isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
                }
            }, completionHandler: { success, error in
                if success {
                    finish(.success(()))
                } else {
                    finish(.failure(.failed(error?.localizedDescription ?? "Photos save failed")))
                }
            })
        }
    }
}
