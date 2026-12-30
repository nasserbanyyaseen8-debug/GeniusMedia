import Foundation
import Combine

/// JSON written by the Share Extension into the App Group container.
struct SharedImportBatch: Codable {
    var links: [String]
    var attachments: [String]

    init(links: [String] = [], attachments: [String] = []) {
        self.links = links
        self.attachments = attachments
    }
}

/// Bridges the Share Extension inbox (App Group) with the main app.
final class SharedInboxService: ObservableObject {
    @Published private(set) var pendingLinks: [String] = []
    /// Bumps after every inbox scan that actually imported something.
    @Published private(set) var inboxVersion: Int = 0
    @Published private(set) var lastImportSummary: String?

    private let fileStore: FileStore
    private let settings: AppSettings
    private let router: AppRouter

    init(fileStore: FileStore, settings: AppSettings, router: AppRouter) {
        self.fileStore = fileStore
        self.settings = settings
        self.router = router
    }

    /// Reads pending.json, appends links and moves attachment files into the library.
    func processPendingImports() {
        let pendingURL = StoragePaths.pendingImportsURL
        guard FileManager.default.fileExists(atPath: pendingURL.path) else { return }
        guard let data = try? Data(contentsOf: pendingURL) else { return }
        let decoder = JSONDecoder()
        guard let batch = try? decoder.decode(SharedImportBatch.self, from: data) else {
            try? FileManager.default.removeItem(at: pendingURL)
            return
        }
        // Remove inbox file first so a failure can't cause endless re-import loops.
        try? FileManager.default.removeItem(at: pendingURL)

        var changedFiles = false
        let validLinks = batch.links
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { LinkExtractor.firstURL(in: $0) != nil }
        for link in validLinks where !pendingLinks.contains(link) {
            pendingLinks.append(link)
        }

        if !batch.attachments.isEmpty, let folder = try? ensureImportsFolder() {
            for fileName in batch.attachments {
                let source = StoragePaths.sharedAttachmentsDirectory.appendingPathComponent(fileName)
                guard FileManager.default.fileExists(atPath: source.path) else { continue }
                if (try? fileStore.repository.importFile(from: source, preferredFileName: fileName, toFolderPath: folder.relativePath)) != nil {
                    changedFiles = true
                }
            }
        }

        if changedFiles { fileStore.markChanged() }
        if !validLinks.isEmpty {
            lastImportSummary = settings.strings.sharedImportsFolder
            router.selectedTab = .home
        }
        inboxVersion &+= 1
    }

    /// Home consumes one shared link at a time.
    func consumeNextLink() -> String? {
        guard !pendingLinks.isEmpty else { return nil }
        return pendingLinks.removeFirst()
    }

    private func ensureImportsFolder() throws -> FileItem {
        let repository = fileStore.repository
        // Reuse any existing imports folder regardless of current app language.
        for name in ["المشاركات", "Shared"] {
            let url = repository.url(forRelativePath: name)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                return try repository.item(atRelativePath: name)
            }
        }
        return try repository.ensureRootFolder(preferredName: settings.strings.sharedImportsFolder)
    }
}
