import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var inbox: SharedInboxService

    var body: some View {
        ZStack {
            GeniusBackground()
            // Flipping direction in place stutters and can crash, so start the screens afresh.
            MainTabView()
                .id(settings.language)
        }
        .environment(\.layoutDirection, settings.layoutDirection)
        .environment(\.locale, settings.locale)
        .preferredColorScheme(settings.preferredColorScheme)
        .fullScreenCover(isPresented: $router.isWelcomePresented) {
            WelcomeView(onEnter: { router.dismissWelcome() })
                .environmentObject(settings)
                .environment(\.layoutDirection, settings.layoutDirection)
                .environment(\.locale, settings.locale)
                .preferredColorScheme(settings.preferredColorScheme)
        }
        .onAppear {
            inbox.processPendingImports()
            router.presentWelcomeIfNeeded()
        }
        .onOpenURL { url in
            guard url.scheme?.lowercased() == "geniusmedia" else { return }
            inbox.processPendingImports()
            router.selectedTab = .home
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            inbox.processPendingImports()
        }
    }
}
