import SwiftUI
import UIKit

struct MainTabView: View {
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch router.selectedTab {
                case .home:
                    HomeView()
                case .downloads:
                    DownloadsView()
                case .files:
                    LibraryView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)

            FloatingTabBar(selection: $router.selectedTab)
                .padding(.bottom, 6)
        }
        .animation(.easeInOut(duration: 0.22), value: router.selectedTab)
    }
}

struct FloatingTabBar: View {
    @Binding var selection: AppTab
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var animation

    private var s: L10n { settings.strings }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                tabButton(tab)
            }
        }
        .padding(6)
        .background(
            ZStack {
                VisualEffectView(effect: UIBlurEffect(style: colorScheme == .dark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight))
                Color.gmCard.opacity(colorScheme == .dark ? 0.52 : 0.60)
            }
            .clipShape(Capsule(style: .continuous))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.22 : 0.85),
                            Color.gmAccent.opacity(colorScheme == .dark ? 0.38 : 0.18),
                            Color.gmAccentBlue.opacity(colorScheme == .dark ? 0.24 : 0.14)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: colorScheme == .dark ? Color.black.opacity(0.42) : Color(hex: "#4C1D95").opacity(0.16), radius: 22, x: 0, y: 10)
        .padding(.horizontal, 16)
    }

    private func tabButton(_ tab: AppTab) -> some View {
        let selected = selection == tab
        return Button {
            guard selection != tab else { return }
            Haptics.selection()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                selection = tab
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon(for: tab))
                    .font(.system(size: 16, weight: .bold))
                if selected {
                    Text(title(for: tab))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .foregroundColor(selected ? .white : .gmTextSecondary)
            .padding(.horizontal, selected ? 13 : 11)
            .frame(height: 46)
            .frame(maxWidth: selected ? .infinity : nil)
            .background(
                ZStack {
                    if selected {
                        Capsule(style: .continuous)
                            .fill(Color.gmGradient)
                            .matchedGeometryEffect(id: "selectedTabPill", in: animation)
                            .shadow(color: Color.gmAccent.opacity(0.4), radius: 10, x: 0, y: 4)
                    }
                }
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title(for: tab))
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    private func icon(for tab: AppTab) -> String {
        switch tab {
        case .home: return "house.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .files: return "folder.fill"
        case .settings: return "gearshape.fill"
        }
    }

    private func title(for tab: AppTab) -> String {
        switch tab {
        case .home: return s.tabHome
        case .downloads: return s.tabDownloads
        case .files: return s.tabFiles
        case .settings: return s.tabSettings
        }
    }
}
