import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String, completionHandler: @escaping () -> Void) {
        if identifier == AppConfig.backgroundSessionIdentifier {
            DownloadManager.handleBackgroundEvents(completionHandler: completionHandler)
        } else {
            completionHandler()
        }
    }
}

@main
struct GeniusMediaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(container)
                .environmentObject(container.settings)
                .environmentObject(container.router)
                .environmentObject(container.downloads)
                .environmentObject(container.inbox)
                .environmentObject(container.homeViewModel)
                .environmentObject(container.downloadsViewModel)
                .environmentObject(container.libraryViewModel)
                .environmentObject(container.settingsViewModel)
        }
    }
}
