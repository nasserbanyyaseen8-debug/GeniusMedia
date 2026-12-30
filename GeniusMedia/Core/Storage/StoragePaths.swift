import Foundation

enum StoragePaths {
    static let fileManager = FileManager.default

    /// User-visible library. Lives in Documents so it also appears in the Files app.
    static var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var libraryRoot: URL {
        documentsDirectory.appendingPathComponent("GeniusMedia", isDirectory: true)
    }

    static var applicationSupport: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("GeniusMedia", isDirectory: true)
    }

    static var processingDirectory: URL {
        applicationSupport.appendingPathComponent("Processing", isDirectory: true)
    }

    static var cachesDirectory: URL {
        fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    static var temporaryDirectory: URL {
        URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    static var downloadsPersistenceURL: URL {
        applicationSupport.appendingPathComponent("downloads.json", isDirectory: false)
    }

    /// App Group container shared with the Share Extension. Falls back to a local
    /// directory only when running without App Group entitlement (e.g. unsigned simulator).
    static var sharedContainer: URL {
        if let group = fileManager.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroupIdentifier) {
            return group
        }
        let fallback = applicationSupport.appendingPathComponent("SharedGroupFallback", isDirectory: true)
        ensureDirectory(fallback)
        return fallback
    }

    static var sharedInboxDirectory: URL {
        let url = sharedContainer.appendingPathComponent("Inbox", isDirectory: true)
        ensureDirectory(url)
        return url
    }

    static var sharedAttachmentsDirectory: URL {
        let url = sharedInboxDirectory.appendingPathComponent("Attachments", isDirectory: true)
        ensureDirectory(url)
        return url
    }

    static var pendingImportsURL: URL {
        sharedInboxDirectory.appendingPathComponent("pending.json", isDirectory: false)
    }

    static func ensureCoreDirectories() {
        ensureDirectory(libraryRoot)
        ensureDirectory(applicationSupport)
        ensureDirectory(processingDirectory)
    }

    static func ensureDirectory(_ url: URL) {
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
        }
    }

    static func url(forRelativePath path: String) -> URL {
        guard !path.isEmpty else { return libraryRoot }
        var url = libraryRoot
        for component in path.split(separator: "/").map(String.init) where !component.isEmpty {
            url.appendPathComponent(component)
        }
        return url
    }
}

enum StorageManager {
    /// Recursively measures files and folders on disk.
    static func sizeInBytes(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = StoragePaths.fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    static func librarySizeInBytes() -> Int64 {
        sizeInBytes(of: StoragePaths.libraryRoot)
    }

    static func cacheSizeInBytes() -> Int64 {
        let cacheURL = StoragePaths.cachesDirectory
        let items = (try? StoragePaths.fileManager.contentsOfDirectory(at: cacheURL, includingPropertiesForKeys: nil, options: [])) ?? []
        let cacheBytes = items.reduce(Int64(0)) { $0 + sizeInBytes(of: $1) }

        let tmpURL = StoragePaths.temporaryDirectory
        let tmpItems = (try? StoragePaths.fileManager.contentsOfDirectory(at: tmpURL, includingPropertiesForKeys: nil, options: [])) ?? []
        let tmpBytes = tmpItems.reduce(Int64(0)) { $0 + sizeInBytes(of: $1) }
        return cacheBytes + tmpBytes
    }

    /// Cleans Caches and tmp. Never touches the library, processing staging or persistence.
    static func clearCache() -> Int64 {
        let before = cacheSizeInBytes()
        let fm = StoragePaths.fileManager

        if let cacheItems = try? fm.contentsOfDirectory(at: StoragePaths.cachesDirectory, includingPropertiesForKeys: nil, options: []) {
            for item in cacheItems where item.lastPathComponent != "com.apple.nsurlsessiond" {
                // Ignore temporary errors for items in use; remove what we can.
                try? fm.removeItem(at: item)
            }
        }
        if let tmpItems = try? fm.contentsOfDirectory(at: StoragePaths.temporaryDirectory, includingPropertiesForKeys: nil, options: []) {
            for item in tmpItems where !item.lastPathComponent.hasPrefix("CFNetworkDownload") {
                try? fm.removeItem(at: item)
            }
        }
        URLCache.shared.removeAllCachedResponses()
        let after = cacheSizeInBytes()
        return max(0, before - after)
    }
}
