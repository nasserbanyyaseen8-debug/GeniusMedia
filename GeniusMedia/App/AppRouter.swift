import Foundation
import Combine

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case downloads
    case files
    case settings

    var id: String { rawValue }
}

final class AppRouter: ObservableObject {
    @Published var selectedTab: AppTab = .home
    @Published var isWelcomePresented = false
    @Published var inboxPulse = 0

    /// Auto-paste only once per app session, when Home first opens.
    var didAutoPasteThisSession = false
    private var didCheckLaunchWelcome = false

    func presentWelcomeIfNeeded() {
        guard !didCheckLaunchWelcome else { return }
        didCheckLaunchWelcome = true
        let hidden = UserDefaults.standard.bool(forKey: AppDefaults.hideWelcomeKey)
        if !hidden {
            DispatchQueue.main.async { [weak self] in
                self?.isWelcomePresented = true
            }
        }
    }

    func dismissWelcome() {
        isWelcomePresented = false
    }

    func showWelcomeAgain() {
        UserDefaults.standard.set(false, forKey: AppDefaults.hideWelcomeKey)
        isWelcomePresented = true
    }

    func openFiles() {
        selectedTab = .files
    }

    func openHome() {
        selectedTab = .home
    }
}
