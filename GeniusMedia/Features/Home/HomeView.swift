import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var vm: HomeViewModel
    @EnvironmentObject private var settings: AppSettings

    private var s: L10n { settings.strings }

    private let qualityColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private let formatColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            ZStack {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        header
                        linkCard
                        sourcePreview
                        optionsCard
                        startSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 130)
                }
                .toastOverlay($vm.toast)
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear { vm.onAppear() }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScreenHeader(title: s.homeTitle, subtitle: s.homeSubtitle)
            HStack(spacing: 8) {
                BadgePill(text: s.homeGreeting, color: .gmAccent, icon: "hand.wave.fill")
                BadgePill(text: s.homeBadge, color: .gmAccentBlue, icon: "checkmark.seal.fill")
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Link input

    private var linkCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "link.circle.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.gmAccent)
                    Text(s.linkFieldTitle)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                    Spacer()
                    if vm.extractedInfo != nil {
                        BadgePill(text: s.extractorSource, color: .gmAccentBlue, icon: "server.rack")
                    } else if vm.directInfo != nil {
                        BadgePill(text: s.directSource, color: .gmAccent, icon: "bolt.fill")
                    }
                }

                HStack(spacing: 10) {
                    Image(systemName: "globe")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.gmTextTertiary)
                    TextField(s.linkPlaceholder, text: $vm.urlText)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                        .accentColor(.gmAccent)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .environment(\.layoutDirection, .leftToRight)
                        .multilineTextAlignment(.leading)
                    statusIcon
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.gmField)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(fieldBorderColor, lineWidth: 1.2)
                )

                HStack(spacing: 10) {
                    Button {
                        vm.pasteFromClipboard()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.clipboard.fill")
                            Text(s.pasteFromClipboard).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(cornerRadius: 15, height: 44, tint: .gmAccent))

                    if !vm.urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            Haptics.impact(.light)
                            vm.retryInspection()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                Text(s.checkLink).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SoftButtonStyle(cornerRadius: 15, height: 44, tint: .gmAccentBlue))
                        .disabled(vm.isChecking)
                    }
                }

                statusArea
            }
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch vm.linkState {
        case .idle:
            EmptyView()
        case .checking:
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .gmAccent))
        case .resolved:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.gmSuccess)
                .transition(.scale.combined(with: .opacity))
        case .failed:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.gmDanger)
                .transition(.scale.combined(with: .opacity))
        }
    }

    private var fieldBorderColor: Color {
        switch vm.linkState {
        case .idle: return Color.gmSeparator
        case .checking: return Color.gmAccent.opacity(0.65)
        case .resolved: return Color.gmSuccess.opacity(0.7)
        case .failed: return Color.gmDanger.opacity(0.65)
        }
    }

    @ViewBuilder
    private var statusArea: some View {
        switch vm.linkState {
        case .idle:
            VStack(alignment: .leading, spacing: 8) {
                Text(s.extractingNote)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.gmTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    platformTag("YouTube", color: .gmDanger)
                    platformTag("Instagram", color: .gmAccent)
                    platformTag("TikTok", color: .gmAccentBlue)
                    platformTag("X", color: .gmTextPrimary)
                    platformTag("MP4", color: .gmSuccess)
                }
            }
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .gmAccent))
                    .scaleEffect(0.8)
                Text(s.checkingLink)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmAccent)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
        case .resolved(let source):
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(.gmSuccess)
                Text(sourceLabel(source))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmSuccess)
                Spacer(minLength: 0)
            }
        case .failed(let failure):
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.gmDanger)
                        .font(.system(size: 14, weight: .bold))
                        .padding(.top, 1)
                    Text(vm.failureMessage(failure))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.gmTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    if failure.requiresServerSettings {
                        Button {
                            vm.openSettings()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "gearshape.fill")
                                Text(s.tabSettings)
                            }
                        }
                        .buttonStyle(SoftButtonStyle(cornerRadius: 12, height: 38, tint: .gmAccent))
                    }
                    Button {
                        vm.retryInspection()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                            Text(s.retry)
                        }
                    }
                    .buttonStyle(SoftButtonStyle(cornerRadius: 12, height: 38, tint: .gmAccentBlue))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.gmDanger.opacity(0.09))
            )
        }
    }

    private func sourceLabel(_ source: ResolvedSource) -> String {
        switch source {
        case .direct: return s.linkReadyDirect
        case .extracted: return s.linkReadyExtracted
        }
    }

    private func platformTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(color.opacity(0.11)))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    // MARK: - Source preview

    @ViewBuilder
    private var sourcePreview: some View {
        switch vm.linkState {
        case .resolved(.extracted(let info)):
            GlassCard(cornerRadius: 24, padding: 14) {
                HStack(alignment: .top, spacing: 12) {
                    RemoteImageView(url: info.thumbnail.flatMap { URL(string: $0) })
                        .frame(width: 104, height: 74)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.gmSeparator, lineWidth: 1)
                        )
                    VStack(alignment: .leading, spacing: 5) {
                        Text(info.title)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        if let uploader = info.uploader, !uploader.isEmpty {
                            Text(uploader)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.gmAccentBlue)
                                .lineLimit(1)
                        }
                        HStack(spacing: 6) {
                            if let duration = vm.extractedDurationText {
                                BadgePill(text: duration, color: .gmAccent, icon: "clock.fill")
                            }
                            BadgePill(text: s.extractorSource, color: .gmAccentBlue, icon: "server.rack")
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        case .resolved(.direct(let info)):
            GlassCard(cornerRadius: 24, padding: 14) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.gmAccent.opacity(0.14))
                            .frame(width: 52, height: 52)
                        Image(systemName: info.fileExtension == "mkv" ? "film.fill" : (LinkInspector.nativeAudioExtensions.contains(info.fileExtension) ? "music.note" : "play.rectangle.fill"))
                            .font(.system(size: 21, weight: .bold))
                            .foregroundColor(.gmAccent)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.suggestedFileName)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            if let size = info.fileSize, size > 0 {
                                BadgePill(text: ByteFormatter.string(bytes: size, language: settings.language), color: .gmAccentBlue, icon: "internaldrive.fill")
                            }
                            if info.supportsRanges {
                                BadgePill(text: "Range", color: .gmSuccess, icon: "arrow.down.to.line")
                            }
                            BadgePill(text: info.fileExtension.uppercased(), color: .gmAccent, icon: nil)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Options matrix

    private var optionsCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 16) {
                SectionTitle(title: s.qualityTitle, subtitle: vm.selection.mode == .audioOnly ? s.audioQualityNote : nil)
                LazyVGrid(columns: qualityColumns, spacing: 10) {
                    ForEach(VideoQuality.allCases) { quality in
                        SelectChip(
                            title: quality.rawValue,
                            subtitle: qualitySubtitle(quality),
                            systemImage: quality == .uhd4K ? "sparkles" : "rectangle.fill",
                            isSelected: vm.selection.quality == quality && vm.selection.mode == .videoWithAudio,
                            isEnabled: vm.isQualityAvailable(quality),
                            action: { vm.selectQuality(quality) }
                        )
                    }
                }
                .opacity(vm.selection.mode == .audioOnly ? 0.62 : 1)

                Divider().background(Color.gmSeparator)

                SectionTitle(title: s.modeTitle)
                HStack(spacing: 10) {
                    SelectChip(
                        title: s.modeVideo,
                        systemImage: "film.fill",
                        isSelected: vm.selection.mode == .videoWithAudio,
                        action: { vm.selectMode(.videoWithAudio) }
                    )
                    SelectChip(
                        title: s.modeAudio,
                        systemImage: "music.note",
                        isSelected: vm.selection.mode == .audioOnly,
                        action: { vm.selectMode(.audioOnly) }
                    )
                }

                SectionTitle(title: s.formatTitle)
                LazyVGrid(columns: formatColumns, spacing: 10) {
                    ForEach(MediaFormat.allCases) { format in
                        let modeMatches = format.mode == vm.selection.mode
                        SelectChip(
                            title: format.rawValue,
                            subtitle: format.isAudio ? s.kindAudio : s.kindVideo,
                            systemImage: format.systemImage,
                            isSelected: vm.selection.format == format,
                            isEnabled: modeMatches && vm.isFormatAvailable(format),
                            action: { vm.selectFormat(format) }
                        )
                    }
                }
            }
        }
    }

    private func qualitySubtitle(_ quality: VideoQuality) -> String {
        switch quality {
        case .uhd4K: return "2160p"
        case .fullHD: return "1080p"
        case .hd: return "720p"
        case .sd: return "480p"
        }
    }

    // MARK: - Start

    private var startSection: some View {
        VStack(spacing: 12) {
            Button {
                vm.startDownload()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 19, weight: .bold))
                    Text(s.startDownload)
                }
            }
            .buttonStyle(GradientButtonStyle(cornerRadius: 20, height: 58))
            .disabled(!vm.canStart)
            .animation(.easeInOut(duration: 0.2), value: vm.canStart)
            .accessibilityHint(s.startDownload)

            if let note = vm.planNote {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: vm.canStart ? "info.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(vm.canStart ? .gmAccentBlue : .gmWarning)
                        .padding(.top, 1)
                    Text(note)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(vm.canStart ? .gmTextSecondary : .gmWarning)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                .transition(.opacity)
            }

            if vm.settings.extractorBaseURLValue == nil {
                Button {
                    vm.openSettings()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "server.rack")
                        Text(s.extractorSection)
                        Spacer()
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .bold))
                            .environment(\.layoutDirection, settings.language.layoutDirection)
                    }
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmTextSecondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.gmCard.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.gmSeparator, lineWidth: 1)
                    )
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }
}
