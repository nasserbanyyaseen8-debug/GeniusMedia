import Foundation

enum VideoQuality: String, CaseIterable, Identifiable, Codable {
    case uhd4K = "4K"
    case fullHD = "1080p"
    case hd = "720p"
    case sd = "480p"

    var id: String { rawValue }

    var maxHeight: Int {
        switch self {
        case .uhd4K: return 2160
        case .fullHD: return 1080
        case .hd: return 720
        case .sd: return 480
        }
    }
}

enum MediaFormat: String, CaseIterable, Identifiable, Codable {
    case mp4 = "MP4"
    case mkv = "MKV"
    case m4a = "M4A"
    case mp3 = "MP3"

    var id: String { rawValue }

    var fileExtension: String { rawValue.lowercased() }

    var isAudio: Bool { self == .m4a || self == .mp3 }

    var mode: DownloadMode { isAudio ? .audioOnly : .videoWithAudio }

    var systemImage: String {
        switch self {
        case .mp4, .mkv: return "film.fill"
        case .m4a, .mp3: return "music.note"
        }
    }
}

enum DownloadMode: String, CaseIterable, Identifiable, Codable {
    case videoWithAudio
    case audioOnly

    var id: String { rawValue }

    var formats: [MediaFormat] {
        switch self {
        case .videoWithAudio: return [.mp4, .mkv]
        case .audioOnly: return [.m4a, .mp3]
        }
    }
}

struct DownloadSelection: Codable, Equatable {
    var quality: VideoQuality
    var format: MediaFormat
    var mode: DownloadMode

    var isValidCombination: Bool {
        format.mode == mode
    }

    /// Keeps format and mode consistent after the user switches mode.
    mutating func normalize() {
        if format.mode != mode {
            format = mode.formats.first ?? .mp4
        }
    }
}

enum DownloadState: String, Codable {
    case queued
    case downloading
    case paused
    case waitingForWiFi
    case processing
    case completed
    case failed
    case cancelled

    var isActive: Bool {
        switch self {
        case .queued, .downloading, .paused, .waitingForWiFi, .processing: return true
        default: return false
        }
    }

    var canRetry: Bool {
        switch self {
        case .failed, .cancelled: return true
        default: return false
        }
    }
}

enum DownloadOrigin: String, Codable {
    case direct
    case extractor
}

/// Post-download work required for natively downloaded direct files.
enum DownloadProcessing: Codable, Equatable {
    case passthrough
    case videoMP4
    case audioM4A
}

struct DownloadRequest {
    let originalURL: URL
    let downloadURL: URL
    let title: String
    let sourceExtension: String
    let selection: DownloadSelection
    let processing: DownloadProcessing
    let origin: DownloadOrigin
    let expectedFileSize: Int64?
}

struct DownloadItem: Identifiable, Codable, Equatable {
    let id: UUID
    var sourceURL: URL
    var downloadURL: URL
    var title: String
    var selection: DownloadSelection
    var origin: DownloadOrigin
    var processing: DownloadProcessing
    var sourceExtension: String
    var state: DownloadState
    var progress: Double
    var bytesReceived: Int64
    var totalBytes: Int64
    var speedBytesPerSecond: Double
    var etaSeconds: TimeInterval?
    var createdAt: Date
    var updatedAt: Date
    var completedAt: Date?
    var libraryPath: String?
    var errorMessage: String?
    var taskIdentifier: Int?
    var autoSavedToPhotos: Bool
    var outputFileName: String?

    var isIndeterminate: Bool { totalBytes <= 0 }
}

enum DownloadFilter: String, CaseIterable, Identifiable {
    case all
    case active
    case completed
    case failed

    var id: String { rawValue }
}
