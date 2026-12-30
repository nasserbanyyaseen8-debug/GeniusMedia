import Foundation
import Combine

/// Single composition root for the app. Owns services and view models so tab
/// switches never lose state.
final class AppContainer: ObservableObject {
    let settings: AppSettings
    let router: AppRouter
    let fileStore: FileStore
    let downloads: DownloadManager
    let inbox: SharedInboxService
    let homeViewModel: HomeViewModel
    let downloadsViewModel: DownloadsViewModel
    let libraryViewModel: LibraryViewModel
    let settingsViewModel: SettingsViewModel

    init() {
        AppDefaults.register()
        StoragePaths.ensureCoreDirectories()

        let settings = AppSettings()
        let router = AppRouter()
        let fileStore = FileStore()
        let downloads = DownloadManager(settings: settings, fileStore: fileStore)
        let inbox = SharedInboxService(fileStore: fileStore, settings: settings, router: router)

        self.settings = settings
        self.router = router
        self.fileStore = fileStore
        self.downloads = downloads
        self.inbox = inbox
        self.homeViewModel = HomeViewModel(settings: settings, router: router, downloads: downloads, inbox: inbox)
        self.downloadsViewModel = DownloadsViewModel(downloads: downloads, settings: settings, router: router)
        self.libraryViewModel = LibraryViewModel(store: fileStore, settings: settings)
        self.settingsViewModel = SettingsViewModel(settings: settings, router: router, fileStore: fileStore, downloads: downloads)
    }
}
