import Foundation

enum FileCategory: String, CaseIterable, Codable, Hashable {
    case video
    case audio
    case image
    case archive
    case document
    case other

    static func detect(extension ext: String) -> FileCategory {
        let e = ext.lowercased()
        if ["mp4", "mkv", "mov", "m4v", "avi", "webm", "flv", "wmv", "3gp", "ts", "m2ts", "mpg", "mpeg"].contains(e) { return .video }
        if ["mp3", "m4a", "wav", "aac", "flac", "ogg", "opus", "wma", "aiff", "aif", "caf", "alac"].contains(e) { return .audio }
        if ["jpg", "jpeg", "png", "gif", "heic", "heif", "webp", "bmp", "tif", "tiff", "svg"].contains(e) { return .image }
        if ["zip", "rar", "7z", "tar", "gz", "bz2", "xz", "tgz", "zst"].contains(e) { return .archive }
        if ["pdf", "txt", "rtf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "html", "htm", "json", "xml", "md", "csv", "epub"].contains(e) { return .document }
        return .other
    }
}

struct FileItem: Identifiable, Equatable, Hashable {
    /// Path relative to the library root, using "/" separators. Empty string means root.
    let relativePath: String
    let name: String
    let isDirectory: Bool
    let size: Int64
    let createdAt: Date
    let modifiedAt: Date
    let category: FileCategory?
    let fileExtension: String

    var id: String { relativePath }

    var parentPath: String {
        let parts = relativePath.split(separator: "/").map(String.init)
        return parts.dropLast().joined(separator: "/")
    }

    var categoryOrOther: FileCategory { category ?? .other }
}

enum FileFilter: String, CaseIterable, Identifiable {
    case all
    case video
    case audio
    case image
    case archive

    var id: String { rawValue }

    var category: FileCategory? {
        switch self {
        case .all: return nil
        case .video: return .video
        case .audio: return .audio
        case .image: return .image
        case .archive: return .archive
        }
    }
}

enum FileSortField: String, CaseIterable, Identifiable {
    case name
    case date
    case size
    case type

    var id: String { rawValue }
}

struct FolderDestination: Identifiable, Equatable {
    let relativePath: String
    let name: String
    let depth: Int
    let isRoot: Bool

    var id: String { relativePath.isEmpty ? "__root__" : relativePath }
}

enum FileRepositoryError: Error, Equatable {
    case invalidName
    case nameTaken
    case notFound
    case cannotMoveIntoSelf
    case sameLocation
    case io(String)
}

enum FileOperationError: Error, Equatable, Identifiable {
    case repository(FileRepositoryError)
    case photoDenied
    case photoUnsupported
    case photoFailed

    var id: String { String(describing: self) }
}

struct LibraryState: Equatable {
    enum Content: Equatable {
        case loading
        case loaded([FileItem])
        case empty
        case error(String)
    }

    let content: Content
    /// True when the displayed list is a cross-folder search result.
    let isSearchResult: Bool
    /// True when the current folder and filter produced no matches, but the folder isn't empty.
    let isFilteredEmpty: Bool

    static let loading = LibraryState(content: .loading, isSearchResult: false, isFilteredEmpty: false)
}
