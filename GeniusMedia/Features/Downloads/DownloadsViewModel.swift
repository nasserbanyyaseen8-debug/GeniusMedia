import Foundation
import Combine

final class DownloadsViewModel: ObservableObject {
    let downloads: DownloadManager
    let settings: AppSettings
    let router: AppRouter

    @Published var filter: DownloadFilter = .all
    private var cancellables = Set<AnyCancellable>()

    init(downloads: DownloadManager, settings: AppSettings, router: AppRouter) {
        self.downloads = downloads
        self.settings = settings
        self.router = router
        // Forward every nested download change (items, toast, ...) to this view model.
        downloads.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var strings: L10n { settings.strings }

    var items: [DownloadItem] {
        let all = downloads.items
        switch filter {
        case .all: return all
        case .active: return all.filter { $0.state.isActive }
        case .completed: return all.filter { $0.state == .completed }
        case .failed: return all.filter { $0.state == .failed || $0.state == .cancelled }
        }
    }

    var allItems: [DownloadItem] { downloads.items }

    func count(for filter: DownloadFilter) -> Int {
        let all = downloads.items
        switch filter {
        case .all: return all.count
        case .active: return all.filter { $0.state.isActive }.count
        case .completed: return all.filter { $0.state == .completed }.count
        case .failed: return all.filter { $0.state == .failed || $0.state == .cancelled }.count
        }
    }

    func title(for filter: DownloadFilter) -> String {
        switch filter {
        case .all: return strings.filterAll
        case .active: return strings.filterActive
        case .completed: return strings.filterDone
        case .failed: return strings.filterFailed
        }
    }

    func stateTitle(for item: DownloadItem) -> String {
        switch item.state {
        case .queued: return strings.stateQueued
        case .downloading: return strings.stateDownloading
        case .paused: return strings.statePaused
        case .waitingForWiFi: return strings.stateWaitingWiFi
        case .processing: return strings.stateProcessing
        case .completed: return strings.stateCompleted
        case .failed: return strings.stateFailed
        case .cancelled: return strings.stateCancelled
        }
    }

    func stateColor(for state: DownloadState) -> String {
        switch state {
        case .completed: return "success"
        case .failed: return "danger"
        case .paused, .waitingForWiFi: return "warning"
        case .processing: return "blue"
        case .cancelled: return "muted"
        default: return "accent"
        }
    }

    func pause(_ item: DownloadItem) { downloads.pause(item.id) }
    func resume(_ item: DownloadItem) { downloads.resume(item.id) }
    func cancel(_ item: DownloadItem) { downloads.cancel(item.id) }
    func retry(_ item: DownloadItem) { downloads.retry(item.id) }
    func remove(_ item: DownloadItem) { downloads.remove(item.id) }
    func clearCompleted() { downloads.clearCompleted() }

    func openInFiles() {
        router.selectedTab = .files
    }

    func goHome() {
        router.selectedTab = .home
    }
}
