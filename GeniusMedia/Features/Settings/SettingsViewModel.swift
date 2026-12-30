import Foundation
import Combine

enum ConnectionTestState: Equatable {
    case idle
    case testing
    case success(String)
    case failure(String)
}

final class SettingsViewModel: ObservableObject {
    let settings: AppSettings
    let router: AppRouter
    let fileStore: FileStore
    let downloads: DownloadManager
    private let extractor = ExtractorService()

    @Published var draftBaseURL: String
    @Published var draftAPIKey: String
    @Published var connectionState: ConnectionTestState = .idle
    @Published var libraryBytes: Int64 = 0
    @Published var cacheBytes: Int64 = 0
    @Published var isCalculatingStorage: Bool = false
    @Published var isClearingCache: Bool = false
    @Published var showClearCacheConfirm: Bool = false
    @Published var toast: ToastMessage?

    private var cancellables = Set<AnyCancellable>()
    private var testCancellable: AnyCancellable?
    private var toastWork: DispatchWorkItem?
    private var storageGeneration = 0

    init(settings: AppSettings, router: AppRouter, fileStore: FileStore, downloads: DownloadManager) {
        self.settings = settings
        self.router = router
        self.fileStore = fileStore
        self.downloads = downloads
        self.draftBaseURL = settings.extractorBaseURL
        self.draftAPIKey = settings.extractorAPIKey

        fileStore.$revision
            .dropFirst()
            .debounce(for: .milliseconds(450), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.refreshStorage() }
            .store(in: &cancellables)

        downloads.$items
            .map { items in items.filter { $0.state == .completed }.count }
            .removeDuplicates()
            .dropFirst()
            .debounce(for: .milliseconds(450), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.refreshStorage() }
            .store(in: &cancellables)

        refreshStorage()
    }

    var strings: L10n { settings.strings }

    var totalUsedBytes: Int64 { libraryBytes + cacheBytes }

    // MARK: - Extractor server

    func saveServerSettings() {
        let s = strings
        let trimmed = draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let normalized = AppSettings.normalizeBaseURL(trimmed) else {
            showToast(s.serverURLInvalid, style: .error)
            Haptics.notify(.error)
            return
        }
        let cleanURL = normalized.absoluteString
        if settings.saveExtractorSettings(baseURL: cleanURL, apiKey: draftAPIKey) {
            draftBaseURL = settings.extractorBaseURL
            draftAPIKey = settings.extractorAPIKey
            showToast(s.serverURLSaved, style: .success)
            Haptics.notify(.success)
        } else {
            showToast(s.serverURLInvalid, style: .error)
        }
    }

    func testConnection() {
        let s = strings
        let trimmed = draftBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            connectionState = .failure(s.serverNotConfigured)
            Haptics.notify(.error)
            return
        }
        guard let baseURL = AppSettings.normalizeBaseURL(trimmed) else {
            connectionState = .failure(s.serverURLInvalid)
            Haptics.notify(.error)
            return
        }
        let key = draftAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        connectionState = .testing
        testCancellable = extractor.testConnection(baseURL: baseURL, apiKey: key.isEmpty ? nil : key)
            .receive(on: RunLoop.main)
            .sink(receiveCompletion: { [weak self] completion in
                guard let self = self else { return }
                if case .failure(let error) = completion {
                    let ll = self.strings
                    let reason: String
                    switch error {
                    case .network(let message): reason = message
                    case .http(let status, _, _): reason = "HTTP \(status)"
                    default: reason = ll.errServerUnreachable
                    }
                    self.connectionState = .failure(ll.serverFailed(reason))
                    Haptics.notify(.error)
                    self.testCancellable = nil
                }
            }, receiveValue: { [weak self] health in
                guard let self = self else { return }
                let ll = self.strings
                var suffixParts: [String] = []
                if let version = health.version, !version.isEmpty { suffixParts.append("API \(version)") }
                if let ytdlp = health.ytDlp, !ytdlp.isEmpty { suffixParts.append("yt-dlp \(ytdlp)") }
                let suffix = suffixParts.isEmpty ? "" : " (\(suffixParts.joined(separator: " • ")))"
                self.connectionState = .success(ll.serverConnected + suffix)
                Haptics.notify(.success)
                self.testCancellable = nil
            })
    }

    func clearConnectionStateIfEdited() {
        if connectionState != .idle && connectionState != .testing {
            connectionState = .idle
        }
    }

    // MARK: - Storage & cache

    func refreshStorage() {
        storageGeneration += 1
        let generation = storageGeneration
        isCalculatingStorage = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let library = StorageManager.librarySizeInBytes()
            let cache = StorageManager.cacheSizeInBytes()
            DispatchQueue.main.async {
                guard let self = self, generation == self.storageGeneration else { return }
                self.libraryBytes = library
                self.cacheBytes = cache
                self.isCalculatingStorage = false
            }
        }
    }

    func requestClearCache() {
        showClearCacheConfirm = true
    }

    func confirmClearCache() {
        guard !isClearingCache else { return }
        isClearingCache = true
        let s = strings
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let freed = StorageManager.clearCache()
            let library = StorageManager.librarySizeInBytes()
            let cache = StorageManager.cacheSizeInBytes()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.storageGeneration += 1
                self.isClearingCache = false
                self.libraryBytes = library
                self.cacheBytes = cache
                if freed > 0 {
                    self.showToast(s.cacheFreed(ByteFormatter.string(bytes: freed, language: self.settings.language)), style: .success)
                } else {
                    self.showToast(s.clearCacheNothing, style: .info)
                }
                Haptics.notify(.success)
            }
        }
    }

    // MARK: - Welcome & misc

    func reshowWelcome() {
        Haptics.impact(.medium)
        router.showWelcomeAgain()
    }

    func showToast(_ text: String, style: ToastMessage.Style) {
        toastWork?.cancel()
        let message = ToastMessage(text: text, style: style)
        toast = message
        let work = DispatchWorkItem { [weak self] in
            if self?.toast?.id == message.id { self?.toast = nil }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: work)
    }
}
