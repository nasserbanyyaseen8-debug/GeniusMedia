import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject private var vm: DownloadsViewModel
    @EnvironmentObject private var settings: AppSettings

    private var s: L10n { settings.strings }

    var body: some View {
        NavigationView {
            ZStack {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ScreenHeader(
                            title: s.downloadsTitle,
                            subtitle: s.downloadsSubtitle,
                            trailingIcon: hasCompleted ? "trash.fill" : nil,
                            trailingAction: hasCompleted ? { vm.clearCompleted() } : nil
                        )

                        filterRow
                        content
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 130)
                }
                .toastOverlay(downloadToast)
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var downloadToast: Binding<ToastMessage?> {
        Binding(
            get: { vm.downloads.toast },
            set: { vm.downloads.toast = $0 }
        )
    }

    private var hasCompleted: Bool {
        vm.allItems.contains { $0.state == .completed }
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DownloadFilter.allCases) { filter in
                    FilterChip(
                        title: "\(vm.title(for: filter)) • \(vm.count(for: filter))",
                        isSelected: vm.filter == filter
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) { vm.filter = filter }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var content: some View {
        if vm.allItems.isEmpty {
            GlassCard(cornerRadius: 26, padding: 8) {
                StateView(
                    kind: .empty,
                    title: s.emptyDownloadsTitle,
                    message: s.emptyDownloadsMessage,
                    actionTitle: s.goHome,
                    action: { vm.goHome() }
                )
            }
        } else if vm.items.isEmpty {
            GlassCard(cornerRadius: 26, padding: 8) {
                StateView(
                    kind: .empty,
                    title: s.emptyDownloadsTitle,
                    message: s.emptyDownloadsFiltered,
                    actionTitle: nil,
                    action: nil
                )
            }
        } else {
            LazyVStack(spacing: 14) {
                ForEach(vm.items) { item in
                    DownloadCard(
                        item: item,
                        s: s,
                        language: settings.language,
                        onPause: { vm.pause(item) },
                        onResume: { vm.resume(item) },
                        onCancel: { vm.cancel(item) },
                        onRetry: { vm.retry(item) },
                        onRemove: { vm.remove(item) },
                        onOpenFiles: { vm.openInFiles() }
                    )
                }
            }
        }
    }
}

private struct DownloadCard: View {
    let item: DownloadItem
    let s: L10n
    let language: AppLanguage
    let onPause: () -> Void
    let onResume: () -> Void
    let onCancel: () -> Void
    let onRetry: () -> Void
    let onRemove: () -> Void
    let onOpenFiles: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GlassCard(cornerRadius: 24, padding: 15) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(iconTint.opacity(0.14))
                            .frame(width: 48, height: 48)
                        Image(systemName: mediaIcon)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(iconTint)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            BadgePill(text: "\(item.selection.quality.rawValue) • \(item.selection.format.rawValue)", color: iconTint, icon: nil)
                            BadgePill(text: item.origin == .extractor ? s.extractorSource : s.directSource, color: .gmTextSecondary, icon: item.origin == .extractor ? "server.rack" : "bolt.fill")
                        }
                    }
                    Spacer(minLength: 0)
                    stateBadge
                }

                progressSection

                if let error = item.errorMessage, item.state == .failed || item.state == .cancelled {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.gmDanger)
                            .padding(.top, 1)
                        Text(error)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.gmDanger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if item.state == .waitingForWiFi {
                    HStack(spacing: 7) {
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.gmWarning)
                        Text(s.wifiOnlyPausedNote)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.gmWarning)
                    }
                }

                if item.state == .completed, let path = item.libraryPath {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.gmSuccess)
                            Text("\(s.savedInFiles): \(path)")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundColor(.gmTextSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        if item.autoSavedToPhotos {
                            BadgePill(text: s.autoSavedPhotos, color: .gmSuccess, icon: "photo.fill")
                        }
                    }
                }

                if !actions.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                            actionButton(action)
                        }
                    }
                }
            }
        }
    }

    private struct CardAction {
        let title: String
        let icon: String
        let tint: Color
        let handler: () -> Void
    }

    private var actions: [CardAction] {
        switch item.state {
        case .downloading, .queued:
            return [
                CardAction(title: s.pause, icon: "pause.fill", tint: .gmAccent, handler: onPause),
                CardAction(title: s.cancelDownload, icon: "xmark", tint: .gmDanger, handler: onCancel)
            ]
        case .paused:
            return [
                CardAction(title: s.resume, icon: "play.fill", tint: .gmSuccess, handler: onResume),
                CardAction(title: s.cancelDownload, icon: "xmark", tint: .gmDanger, handler: onCancel)
            ]
        case .waitingForWiFi:
            return [
                CardAction(title: s.cancelDownload, icon: "xmark", tint: .gmDanger, handler: onCancel)
            ]
        case .processing:
            return []
        case .completed:
            return [
                CardAction(title: s.openInFiles, icon: "folder.fill", tint: .gmAccent, handler: onOpenFiles),
                CardAction(title: s.removeFromList, icon: "trash", tint: .gmTextSecondary, handler: onRemove)
            ]
        case .failed, .cancelled:
            return [
                CardAction(title: s.retry, icon: "arrow.clockwise", tint: .gmAccentBlue, handler: onRetry),
                CardAction(title: s.removeFromList, icon: "trash", tint: .gmTextSecondary, handler: onRemove)
            ]
        }
    }

    private func actionButton(_ action: CardAction) -> some View {
        Button {
            Haptics.impact(.light)
            action.handler()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: action.icon)
                    .font(.system(size: 11, weight: .bold))
                Text(action.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(SoftButtonStyle(cornerRadius: 13, height: 38, tint: action.tint))
    }

    private var stateBadge: some View {
        BadgePill(text: stateTitle, color: stateColor, icon: nil)
    }

    private var stateTitle: String {
        switch item.state {
        case .queued: return s.stateQueued
        case .downloading: return s.stateDownloading
        case .paused: return s.statePaused
        case .waitingForWiFi: return s.stateWaitingWiFi
        case .processing: return s.stateProcessing
        case .completed: return s.stateCompleted
        case .failed: return s.stateFailed
        case .cancelled: return s.stateCancelled
        }
    }

    private var stateColor: Color {
        switch item.state {
        case .completed: return .gmSuccess
        case .failed, .cancelled: return .gmDanger
        case .paused, .waitingForWiFi: return .gmWarning
        case .processing: return .gmAccentBlue
        default: return .gmAccent
        }
    }

    private var iconTint: Color {
        item.selection.format.isAudio ? .gmAccentBlue : .gmAccent
    }

    private var mediaIcon: String {
        item.selection.format.isAudio ? "music.note" : "film.fill"
    }

    @ViewBuilder
    private var progressSection: some View {
        switch item.state {
        case .completed:
            GradientProgressBar(progress: 1, height: 7)
        case .failed, .cancelled:
            EmptyView()
        case .processing:
            VStack(spacing: 6) {
                GradientProgressBar(progress: 1, height: 7)
                    .opacity(0.7)
                HStack {
                    Text(s.stateProcessing)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.gmAccentBlue)
                    Spacer()
                }
            }
        case .waitingForWiFi, .queued:
            VStack(spacing: 6) {
                GradientProgressBar(progress: max(0.02, item.progress), height: 7)
                HStack {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                    Spacer()
                    if item.totalBytes > 0 {
                        Text(s.progressOf(ByteFormatter.string(bytes: item.bytesReceived, language: language), ByteFormatter.string(bytes: item.totalBytes, language: language)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gmTextTertiary)
                    }
                }
            }
        case .paused:
            VStack(spacing: 6) {
                GradientProgressBar(progress: max(0.02, item.progress), height: 7)
                    .opacity(0.75)
                HStack {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.gmWarning)
                    Spacer()
                    if item.totalBytes > 0 {
                        Text(s.progressOf(ByteFormatter.string(bytes: item.bytesReceived, language: language), ByteFormatter.string(bytes: item.totalBytes, language: language)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gmTextTertiary)
                    }
                }
            }
        case .downloading:
            VStack(spacing: 8) {
                GradientProgressBar(progress: max(0.02, item.progress), height: 8)
                HStack {
                    Text("\(Int((item.progress * 100).rounded()))%")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmAccent)
                    Spacer()
                    if item.totalBytes > 0 {
                        Text(s.progressOf(ByteFormatter.string(bytes: item.bytesReceived, language: language), ByteFormatter.string(bytes: item.totalBytes, language: language)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gmTextSecondary)
                    } else {
                        Text(ByteFormatter.string(bytes: item.bytesReceived, language: language))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.gmTextSecondary)
                    }
                }
                HStack(spacing: 10) {
                    Label(s.speed(item.speedBytesPerSecond), systemImage: "speedometer")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.gmAccentBlue)
                    Spacer()
                    Label(s.remaining(item.etaSeconds), systemImage: "clock.fill")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                }
            }
        }
    }
}
