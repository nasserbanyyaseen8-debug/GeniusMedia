import Foundation

struct ExtractorVariant: Codable, Equatable, Identifiable {
    let quality: String
    let format: String
    let mode: String
    let label: String
    let filesize: Int64?
    let available: Bool
    let downloadURL: String

    var id: String { "\(mode)-\(format)-\(quality)" }

    enum CodingKeys: String, CodingKey {
        case quality, format, mode, label, filesize, available
        case downloadURL = "download_url"
    }

    var mediaFormat: MediaFormat? { MediaFormat(rawValue: format.uppercased()) }
    var videoQuality: VideoQuality? { VideoQuality(rawValue: quality) }
    var downloadMode: DownloadMode { mode == "audio" ? .audioOnly : .videoWithAudio }
}

struct ExtractorInfo: Codable, Equatable {
    let ok: Bool
    let title: String
    let duration: Double?
    let thumbnail: String?
    let uploader: String?
    let webpageURL: String?
    let isDirect: Bool
    let qualities: [String]
    let formats: [String]
    let variants: [ExtractorVariant]

    enum CodingKeys: String, CodingKey {
        case ok, title, duration, thumbnail, uploader, qualities, formats, variants
        case webpageURL = "webpage_url"
        case isDirect = "is_direct"
    }

    /// Finds the backend-prepared variant for the selected mode, format and quality.
    /// Audio variants don't depend on video quality; video variants do.
    func variant(for selection: DownloadSelection) -> ExtractorVariant? {
        let wantedFormat = selection.format.rawValue
        let wantedMode = selection.mode == .audioOnly ? "audio" : "video"
        let candidates = variants.filter {
            $0.format.uppercased() == wantedFormat && $0.mode == wantedMode && $0.available
        }
        if selection.mode == .audioOnly {
            return candidates.first
        }
        // Video variants must match the requested quality exactly; callers
        // (HomeViewModel.adjustQualityIfNeeded / isQualityAvailable) rely on
        // `nil` to detect qualities the backend marked as unavailable.
        return candidates.first(where: { $0.quality == selection.quality.rawValue })
    }
}

struct ExtractorHealth: Codable {
    let status: String
    let version: String?
    let ytDlp: String?

    enum CodingKeys: String, CodingKey {
        case status, version
        case ytDlp = "yt_dlp"
    }
}

struct ExtractorErrorPayload: Codable {
    struct Detail: Codable {
        let code: String?
        let message: String?
    }
    let ok: Bool?
    let error: Detail?
}

enum ExtractorError: Error, Equatable {
    case notConfigured
    case invalidBaseURL
    case invalidURL
    case invalidResponse
    case network(String)
    case http(status: Int, code: String?, message: String?)
    case server(code: String, message: String)
    case decoding

    var code: String? {
        switch self {
        case .http(_, let code, _): return code
        case .server(let code, _): return code
        default: return nil
        }
    }

    var detailMessage: String? {
        switch self {
        case .http(_, _, let message): return message
        case .server(_, let message): return message
        case .network(let message): return message
        default: return nil
        }
    }
}

/// Unified failure model consumed by HomeViewModel and mapped to localized copy.
enum LinkFailure: Equatable {
    case empty
    case invalidURL
    case notDirect
    case noExtractorServer
    case extractor(ExtractorError)
    case directNetwork(String)
    case directHTTP(Int)

    var requiresServerSettings: Bool {
        if case .noExtractorServer = self { return true }
        if case .extractor(let error) = self { return error.code == "unauthorized" }
        return false
    }
}
