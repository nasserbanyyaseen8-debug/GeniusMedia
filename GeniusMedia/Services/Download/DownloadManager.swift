import Foundation
import Combine
import UIKit

/// Background download queue backed by URLSession, persisted to Application Support.
/// Handles pause/resume/cancel/retry, live speed & ETA, Wi-Fi-only gating, post-processing
/// and automatic saving to Photos.
final class DownloadManager: NSObject, ObservableObject {
    @Published private(set) var items: [DownloadItem] = []
    @Published var toast: ToastMessage?

    let settings: AppSettings
    private let fileStore: FileStore
    private let processor = MediaProcessor()
    private let network = NetworkMonitor()
    private var session: URLSession!
    /// Used when the background session can't write its file (common on sideloaded installs).
    private lazy var inAppSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 3
        config.timeoutIntervalForRequest = 600
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
    }()
    private static let inAppKey = "useInAppDownloads"
    private var backgroundTaskByItem: [UUID: UIBackgroundTaskIdentifier] = [:]
    private var lastProgressByItem: [UUID: Date] = [:]
    private var itemByTask: [Int: UUID] = [:]
    private var taskByItem: [UUID: URLSessionDownloadTask] = [:]
    private var sampleByItem: [UUID: (time: Date, bytes: Int64)] = [:]
    private var lastPersistByItem: [UUID: Date] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var backgroundCompletionHandler: (() -> Void)?
    private var didScheduleReconcile = false
    private var didFinishReconciliation = false
    private var toastDismissWork: DispatchWorkItem?

    private static weak var active: DownloadManager?
    private static var pendingBackgroundCompletion: (() -> Void)?

    private let persistURL: URL = StoragePaths.downloadsPersistenceURL

    init(settings: AppSettings, fileStore: FileStore) {
        self.settings = settings
        self.fileStore = fileStore
        super.init()
        StoragePaths.ensureCoreDirectories()
        items = loadPersistedItems()
        DownloadManager.active = self
        if let pending = DownloadManager.pendingBackgroundCompletion {
            backgroundCompletionHandler = pending
            DownloadManager.pendingBackgroundCompletion = nil
        }
        cleanOrphanProcessingFiles()
        configureSession()
        bindObservers()
        preparePersistedStateForLaunch()
    }

    func flashToast(_ message: ToastMessage) {
        toastDismissWork?.cancel()
        toast = message
        let work = DispatchWorkItem { [weak self] in
            if self?.toast?.id == message.id { self?.toast = nil }
        }
        toastDismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: work)
    }

    /// Called from AppDelegate when iOS wakes the app for background URLSession events.
    static func handleBackgroundEvents(completionHandler: @escaping () -> Void) {
        if let active = active {
            active.backgroundCompletionHandler = completionHandler
        } else {
            pendingBackgroundCompletion = completionHandler
        }
    }

    // MARK: - Session setup

    private func configureSession() {
        let config = URLSessionConfiguration.background(withIdentifier: AppConfig.backgroundSessionIdentifier)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        config.httpMaximumConnectionsPerHost = 3
        config.timeoutIntervalForRequest = 600 // the server prepares the file first
        config.timeoutIntervalForResource = 60 * 60 * 24 * 7
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config, delegate: self, delegateQueue: OperationQueue.main)
    }

    private func bindObservers() {
        network.$isOnWiFi
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.startQueuedIfAllowed() }
            .store(in: &cancellables)
        network.$isConnected
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.startQueuedIfAllowed() }
            .store(in: &cancellables)
        settings.$wifiOnly
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.startQueuedIfAllowed() }
            .store(in: &cancellables)
    }

    private func preparePersistedStateForLaunch() {
        let s = settings.strings
        var changed = false
        for index in items.indices {
            let state = items[index].state
            if state == .processing {
                // AVAssetExportSession can't resume after process death.
                items[index].state = .failed
                items[index].errorMessage = s.errorProcessing
                items[index].speedBytesPerSecond = 0
                items[index].etaSeconds = nil
                items[index].taskIdentifier = nil
                changed = true
            } else if state == .completed || state == .failed || state == .cancelled {
                sampleByItem.removeValue(forKey: items[index].id)
            }
        }
        if changed { persist() }
        // Give the background session delegate a moment to deliver completed-task events
        // before we reconcile items whose tasks are no longer known to URLSession.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.reconcileWithSystemTasks()
        }
    }

    private func reconcileWithSystemTasks() {
        guard !didScheduleReconcile else { return }
        didScheduleReconcile = true
        session.getAllTasks { [weak self] tasks in
            DispatchQueue.main.async {
                self?.applyReconciliation(tasks)
            }
        }
    }

    private func applyReconciliation(_ tasks: [URLSessionTask]) {
        didFinishReconciliation = true
        var changed = false
        let downloads = tasks.compactMap { $0 as? URLSessionDownloadTask }
        for index in items.indices {
            let id = items[index].id
            let state = items[index].state
            if taskByItem[id] != nil { continue } // started after launch
            if state == .completed || state == .failed || state == .cancelled || state == .processing { continue }
            if let task = downloads.first(where: { $0.taskDescription == id.uuidString }) {
                taskByItem[id] = task
                itemByTask[task.taskIdentifier] = id
                items[index].taskIdentifier = task.taskIdentifier
                if state == .paused {
                    task.suspend()
                } else if state == .downloading || state == .queued {
                    items[index].state = .downloading
                }
                changed = true
            } else {
                if state == .downloading || state == .queued {
                    items[index].state = .queued
                    items[index].taskIdentifier = nil
                    items[index].speedBytesPerSecond = 0
                    items[index].etaSeconds = nil
                    sampleByItem.removeValue(forKey: id)
                    changed = true
                } else if state == .paused || state == .waitingForWiFi {
                    items[index].taskIdentifier = nil
                }
            }
        }
        if changed { persist() }
        startQueuedIfAllowed()
    }

    private func cleanOrphanProcessingFiles() {
        let fm = FileManager.default
        if let contents = try? fm.contentsOfDirectory(at: StoragePaths.processingDirectory, includingPropertiesForKeys: nil, options: []) {
            for url in contents { try? fm.removeItem(at: url) }
        }
    }

    // MARK: - Persistence

    private func loadPersistedItems() -> [DownloadItem] {
        guard let data = try? Data(contentsOf: persistURL) else { return [] }
        return (try? JSONDecoder().decode([DownloadItem].self, from: data)) ?? []
    }

    private func persist() {
        StoragePaths.ensureCoreDirectories()
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: persistURL, options: .atomic)
    }

    // MARK: - Public queue API

    @discardableResult
    func enqueue(_ request: DownloadRequest) -> DownloadItem {
        let cleanTitle = LinkInspector.sanitizeFileName(request.title)
        let title = cleanTitle.isEmpty ? "Genius Media" : cleanTitle
        let outputName = title + "." + request.selection.format.fileExtension
        let expected = max(0, request.expectedFileSize ?? 0)
        let item = DownloadItem(
            id: UUID(),
            sourceURL: request.originalURL,
            downloadURL: request.downloadURL,
            title: title,
            selection: request.selection,
            origin: request.origin,
            processing: request.processing,
            sourceExtension: request.sourceExtension,
            state: .queued,
            progress: 0,
            bytesReceived: 0,
            totalBytes: expected,
            speedBytesPerSecond: 0,
            etaSeconds: nil,
            createdAt: Date(),
            updatedAt: Date(),
            completedAt: nil,
            libraryPath: nil,
            errorMessage: nil,
            taskIdentifier: nil,
            autoSavedToPhotos: false,
            outputFileName: outputName
        )
        items.insert(item, at: 0)
        persist()
        startDownloadIfAllowed(id: item.id)
        return item
    }

    func pause(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let state = items[index].state
        guard state == .downloading || state == .queued || state == .waitingForWiFi else { return }
        if let task = taskByItem[id] {
            task.suspend()
        }
        items[index].state = .paused
        items[index].speedBytesPerSecond = 0
        items[index].etaSeconds = nil
        items[index].updatedAt = Date()
        sampleByItem.removeValue(forKey: id)
        persist()
        Haptics.impact(.light)
    }

    func resume(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].state == .paused else { return }
        if !network.allowsDownloads(wifiOnly: settings.wifiOnly) {
            items[index].state = .waitingForWiFi
            items[index].updatedAt = Date()
            persist()
            return
        }
        if let task = taskByItem[id] {
            items[index].state = .downloading
            items[index].taskIdentifier = task.taskIdentifier
            items[index].updatedAt = Date()
            sampleByItem[id] = nil
            persist()
            task.resume()
        } else {
            items[index].state = .queued
            items[index].updatedAt = Date()
            persist()
            startDownloadIfAllowed(id: id)
        }
        Haptics.impact(.light)
    }

    func cancel(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let state = items[index].state
        guard state != .completed && state != .processing else { return }
        if let task = taskByItem[id] {
            task.cancel()
            taskByItem.removeValue(forKey: id)
            itemByTask.removeValue(forKey: task.taskIdentifier)
        }
        items[index].state = .cancelled
        items[index].speedBytesPerSecond = 0
        items[index].etaSeconds = nil
        items[index].taskIdentifier = nil
        items[index].updatedAt = Date()
        sampleByItem.removeValue(forKey: id)
        persist()
        Haptics.impact(.medium)
    }

    func retry(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[index].state == .failed || items[index].state == .cancelled else { return }
        items[index].state = .queued
        items[index].errorMessage = nil
        items[index].progress = 0
        items[index].bytesReceived = 0
        items[index].totalBytes = 0
        items[index].speedBytesPerSecond = 0
        items[index].etaSeconds = nil
        items[index].completedAt = nil
        items[index].libraryPath = nil
        items[index].taskIdentifier = nil
        items[index].autoSavedToPhotos = false
        items[index].updatedAt = Date()
        sampleByItem.removeValue(forKey: id)
        persist()
        startDownloadIfAllowed(id: id)
    }

    func remove(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        if items[index].state == .processing { return }
        if let task = taskByItem[id] {
            task.cancel()
            taskByItem.removeValue(forKey: id)
            itemByTask.removeValue(forKey: task.taskIdentifier)
        }
        sampleByItem.removeValue(forKey: id)
        lastPersistByItem.removeValue(forKey: id)
        items.remove(at: index)
        persist()
    }

    func clearCompleted() {
        let removedIDs = items.filter { $0.state == .completed }.map { $0.id }
        items.removeAll { $0.state == .completed }
        for id in removedIDs { sampleByItem.removeValue(forKey: id) }
        persist()
    }

    func item(forLibraryPath path: String) -> DownloadItem? {
        items.first { $0.libraryPath == path }
    }

    // MARK: - Task lifecycle

    private func startQueuedIfAllowed() {
        guard didFinishReconciliation else { return }
        let allowed = network.allowsDownloads(wifiOnly: settings.wifiOnly)
        for index in items.indices {
            let id = items[index].id
            if items[index].state == .waitingForWiFi {
                if allowed { startDownloadIfAllowed(id: id) }
            } else if items[index].state == .queued && taskByItem[id] == nil {
                if allowed { startDownloadIfAllowed(id: id) }
            }
        }
    }

    private func startDownloadIfAllowed(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let state = items[index].state
        guard state == .queued || state == .waitingForWiFi else { return }
        guard taskByItem[id] == nil else { return }
        guard network.allowsDownloads(wifiOnly: settings.wifiOnly) else {
            items[index].state = .waitingForWiFi
            items[index].updatedAt = Date()
            persist()
            return
        }
        var request = URLRequest(url: items[index].downloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 600)
        request.httpMethod = "GET"
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 14_0 like Mac OS X) AppleWebKit/605.1.15 GeniusMedia/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.allowsCellularAccess = !settings.wifiOnly
        if items[index].origin == .extractor, let apiKey = settings.trimmedAPIKey {
            request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        }
        let useInApp = UserDefaults.standard.bool(forKey: Self.inAppKey)
        let task = (useInApp ? inAppSession : session!).downloadTask(with: request)
        if useInApp { beginBackgroundTime(for: id) }
        task.taskDescription = id.uuidString
        taskByItem[id] = task
        itemByTask[task.taskIdentifier] = id
        items[index].state = .downloading
        items[index].taskIdentifier = task.taskIdentifier
        items[index].errorMessage = nil
        items[index].updatedAt = Date()
        sampleByItem[id] = nil
        persist()
        task.resume()
    }

    private func handleCompletion(id: UUID, stagingURL: URL) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            try? FileManager.default.removeItem(at: stagingURL)
            return
        }
        items[index].state = .processing
        items[index].progress = 1
        items[index].speedBytesPerSecond = 0
        items[index].etaSeconds = nil
        items[index].taskIdentifier = nil
        items[index].updatedAt = Date()
        if items[index].totalBytes > 0 { items[index].bytesReceived = items[index].totalBytes }
        let origin = items[index].origin
        let sourceExt = items[index].sourceExtension
        let selection = items[index].selection
        persist()

        if origin == .extractor {
            finalize(id: id, outputURL: stagingURL, stagingURL: nil, didTranscode: false)
            return
        }

        processor.process(source: stagingURL, sourceExtension: sourceExt, selection: selection) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let processed):
                let stagingToRemove: URL? = processed.url.standardizedFileURL == stagingURL.standardizedFileURL ? nil : stagingURL
                self.finalize(id: id, outputURL: processed.url, stagingURL: stagingToRemove, didTranscode: processed.didTranscode)
            case .failure:
                try? FileManager.default.removeItem(at: stagingURL)
                self.markFailed(id: id, message: self.settings.strings.errorProcessing)
            }
        }
    }

    private func finalize(id: UUID, outputURL: URL, stagingURL: URL?, didTranscode: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            try? FileManager.default.removeItem(at: outputURL)
            if let stagingURL = stagingURL { try? FileManager.default.removeItem(at: stagingURL) }
            return
        }
        do {
            let preferred = items[index].outputFileName ?? (items[index].title + "." + items[index].selection.format.fileExtension)
            let imported = try fileStore.repository.importFile(from: outputURL, preferredFileName: preferred, toFolderPath: "")
            if let stagingURL = stagingURL { try? FileManager.default.removeItem(at: stagingURL) }
            items[index].state = .completed
            items[index].progress = 1
            items[index].completedAt = Date()
            items[index].updatedAt = Date()
            items[index].libraryPath = imported.relativePath
            items[index].outputFileName = imported.name
            items[index].errorMessage = nil
            items[index].speedBytesPerSecond = 0
            items[index].etaSeconds = nil
            let finishedID = id
            items[index].bytesReceived = max(items[index].bytesReceived, items[index].totalBytes)
            if items[index].totalBytes > 0 { items[index].bytesReceived = items[index].totalBytes; items[index].progress = 1 }
            persist()
            fileStore.markChanged()
            if settings.autoSavePhotos, imported.category == .video || imported.category == .image {
                let finalURL = fileStore.repository.url(forRelativePath: imported.relativePath)
                PhotoSaver.saveToPhotos(url: finalURL) { [weak self] result in
                    guard let self = self, case .success = result else { return }
                    if let idx = self.items.firstIndex(where: { $0.id == finishedID }) {
                        self.items[idx].autoSavedToPhotos = true
                        self.persist()
                    }
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            if let stagingURL = stagingURL { try? FileManager.default.removeItem(at: stagingURL) }
            markFailed(id: id, message: settings.strings.errorFile)
        }
    }

    private func markFailed(id: UUID, message: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].state = .failed
        items[index].errorMessage = message
        items[index].speedBytesPerSecond = 0
        items[index].etaSeconds = nil
        items[index].taskIdentifier = nil
        items[index].updatedAt = Date()
        sampleByItem.removeValue(forKey: id)
        persist()
    }

    private func isFileWriteError(_ error: Error) -> Bool {
        let codes = [NSURLErrorCannotCreateFile, NSURLErrorCannotOpenFile, NSURLErrorCannotCloseFile,
                     NSURLErrorCannotWriteToFile, NSURLErrorCannotRemoveFile, NSURLErrorCannotMoveFile,
                     NSURLErrorUnknown, NSURLErrorBackgroundSessionWasDisconnected]
        let error = error as NSError
        return error.domain == NSURLErrorDomain && codes.contains(error.code)
    }

    private func retryInApp(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        UserDefaults.standard.set(true, forKey: Self.inAppKey)
        items[index].state = .queued
        items[index].progress = 0
        items[index].bytesReceived = 0
        items[index].taskIdentifier = nil
        sampleByItem.removeValue(forKey: id)
        persist()
        startDownloadIfAllowed(id: id)
    }

    /// Keeps an in-app download alive for a while after the app is left.
    private func beginBackgroundTime(for id: UUID) {
        endBackgroundTime(for: id)
        backgroundTaskByItem[id] = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackgroundTime(for: id)
        }
    }

    private func endBackgroundTime(for id: UUID) {
        guard let task = backgroundTaskByItem.removeValue(forKey: id) else { return }
        UIApplication.shared.endBackgroundTask(task)
    }

    private func friendlyMessage(for error: Error, item: DownloadItem) -> String {
        let s = settings.strings
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return s.errNetwork
            case .badServerResponse, .fileDoesNotExist, .cannotWriteToFile:
                return item.origin == .extractor ? s.errorServerDownload : s.errHTTPStatus
            case .cancelled:
                return s.errorCancelled
            default:
                return item.origin == .extractor ? s.errorServerDownload : s.errNetwork
            }
        }
        return item.origin == .extractor ? s.errorServerDownload : s.errNetwork
    }
}

// MARK: - URLSessionDownloadDelegate

extension DownloadManager: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)),
              let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[index].state == .downloading || items[index].state == .queued else { return }

        let now = Date()
        // A few refreshes a second are plenty; one per packet makes the UI stutter.
        if totalBytesExpectedToWrite <= 0 || totalBytesWritten < totalBytesExpectedToWrite,
           let last = lastProgressByItem[id], now.timeIntervalSince(last) < 0.25 { return }
        lastProgressByItem[id] = now
        items[index].state = .downloading
        items[index].bytesReceived = totalBytesWritten
        if totalBytesExpectedToWrite > 0 {
            items[index].totalBytes = totalBytesExpectedToWrite
            items[index].progress = min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        }
        if let sample = sampleByItem[id] {
            let dt = now.timeIntervalSince(sample.time)
            if dt >= 0.35 {
                let deltaBytes = max(0, totalBytesWritten - sample.bytes)
                let instant = Double(deltaBytes) / dt
                let previous = items[index].speedBytesPerSecond
                let smoothed = previous > 0 ? previous * 0.65 + instant * 0.35 : instant
                items[index].speedBytesPerSecond = smoothed
                if smoothed > 1, totalBytesExpectedToWrite > 0 {
                    items[index].etaSeconds = Double(max(0, totalBytesExpectedToWrite - totalBytesWritten)) / smoothed
                } else {
                    items[index].etaSeconds = nil
                }
                sampleByItem[id] = (now, totalBytesWritten)
            }
        } else {
            sampleByItem[id] = (now, totalBytesWritten)
        }
        items[index].updatedAt = now

        if let last = lastPersistByItem[id], now.timeIntervalSince(last) < 1.0 { return }
        lastPersistByItem[id] = now
        persist()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didResumeAtOffset fileOffset: Int64, expectedTotalBytes: Int64) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)),
              let index = items.firstIndex(where: { $0.id == id }) else { return }
        sampleByItem[id] = nil
        items[index].bytesReceived = fileOffset
        if expectedTotalBytes > 0 {
            items[index].totalBytes = expectedTotalBytes
            items[index].progress = min(1, Double(fileOffset) / Double(expectedTotalBytes))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)),
              let index = items.firstIndex(where: { $0.id == id }) else { return }
        if items[index].state == .cancelled { return }

        // An error page arrives as a normal "download": don't save it as media.
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let payload = (try? Data(contentsOf: location))
                .flatMap { try? JSONDecoder().decode(ExtractorErrorPayload.self, from: $0) }
            let s = settings.strings
            let message = payload?.error?.message.map { s.errExtractorDetail(String($0.prefix(140))) }
                ?? "\(s.errHTTPStatus) (\(http.statusCode))"
            markFailed(id: id, message: message)
            return
        }

        StoragePaths.ensureCoreDirectories()
        let ext = items[index].sourceExtension.isEmpty ? items[index].selection.format.fileExtension : items[index].sourceExtension
        let staging = StoragePaths.processingDirectory.appendingPathComponent("raw-\(id.uuidString)-\(UUID().uuidString).\(ext)")
        let fm = FileManager.default
        do {
            do {
                try fm.moveItem(at: location, to: staging)
            } catch {
                try fm.copyItem(at: location, to: staging)
                try? fm.removeItem(at: location)
            }
        } catch {
            if session !== inAppSession {
                taskByItem.removeValue(forKey: id)
                retryInApp(id)
            } else {
                markFailed(id: id, message: settings.strings.errorFile)
            }
            return
        }
        endBackgroundTime(for: id)
        taskByItem.removeValue(forKey: id)
        itemByTask.removeValue(forKey: downloadTask.taskIdentifier)
        handleCompletion(id: id, stagingURL: staging)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        itemByTask.removeValue(forKey: task.taskIdentifier)
        // A late callback from an old task (cancel then retry) must not touch the new one.
        // (Compared by instance: the two sessions number their tasks separately.)
        if let current = taskByItem[id], current !== task { return }
        taskByItem.removeValue(forKey: id)
        endBackgroundTime(for: id)
        guard let error = error, let index = items.firstIndex(where: { $0.id == id }) else { return }
        if items[index].state == .cancelled || items[index].state == .processing || items[index].state == .completed { return }
        if (error as NSError).domain == NSURLErrorDomain && (error as NSError).code == NSURLErrorCancelled { return }
        if session !== inAppSession, isFileWriteError(error) {
            retryInApp(id)
            return
        }
        let message = "\(friendlyMessage(for: error, item: items[index])) (\((error as NSError).code))"
        markFailed(id: id, message: message)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let handler = self.backgroundCompletionHandler else { return }
            self.backgroundCompletionHandler = nil
            handler()
        }
    }
}
