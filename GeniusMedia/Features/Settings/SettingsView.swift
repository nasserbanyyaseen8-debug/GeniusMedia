import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var vm: SettingsViewModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var router: AppRouter
    @Environment(\.colorScheme) private var colorScheme

    private var s: L10n { settings.strings }

    private let qualityColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationView {
            ZStack {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ScreenHeader(title: s.settingsTitle, subtitle: s.settingsSubtitle)
                        appearanceCard
                        languageCard
                        // Only needed when the app ships without a server and key.
                        if AppConfig.defaultExtractorBaseURL.isEmpty || AppConfig.defaultExtractorAPIKey.isEmpty {
                            extractorCard
                        }
                        downloadsCard
                        storageCard
                        welcomeCard
                        aboutCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 130)
                }
                .toastOverlay($vm.toast)
            }
            .navigationBarHidden(true)
            .alert(isPresented: $vm.showClearCacheConfirm) {
                Alert(
                    title: Text(s.clearCacheConfirmTitle),
                    message: Text(s.clearCacheConfirmMessage),
                    primaryButton: .destructive(Text(s.clearCache)) { vm.confirmClearCache() },
                    secondaryButton: .cancel(Text(s.cancel))
                )
            }
            .onAppear { vm.refreshStorage() }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // MARK: - Appearance

    private var appearanceCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "paintbrush.fill", title: s.appearanceSection, tint: .gmAccent)
                HStack(spacing: 10) {
                    themeChip(title: s.themeDark, icon: "moon.stars.fill", theme: .dark)
                    themeChip(title: s.themeLight, icon: "sun.max.fill", theme: .light)
                    themeChip(title: s.themeAuto, icon: "circle.lefthalf.fill", theme: .system)
                }
            }
        }
    }

    private func themeChip(title: String, icon: String, theme: AppTheme) -> some View {
        let selected = settings.theme == theme
        return Button {
            guard settings.theme != theme else { return }
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.22)) {
                settings.theme = theme
            }
        } label: {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(selected ? .white : .gmTextSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmField)
                    if selected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmGradient)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.22) : Color.gmSeparator, lineWidth: 1)
            )
            .shadow(color: selected ? Color.gmAccent.opacity(0.3) : .clear, radius: 10, x: 0, y: 5)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    // MARK: - Language

    private var languageCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "globe", title: s.languageSection, tint: .gmAccentBlue)
                HStack(spacing: 10) {
                    languageChip(title: s.saudiArabic, icon: "textformat", language: .arabic)
                    languageChip(title: "English", icon: "character.book.closed.fill", language: .english)
                }
            }
        }
    }

    private func languageChip(title: String, icon: String, language: AppLanguage) -> some View {
        let selected = settings.language == language
        return Button {
            guard settings.language != language else { return }
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.22)) {
                settings.language = language
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(selected ? .white : .gmTextSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmField)
                    if selected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmGradient)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.22) : Color.gmSeparator, lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    // MARK: - Extractor server

    private var extractorCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "server.rack", title: s.extractorSection, tint: .gmAccent)

                VStack(alignment: .leading, spacing: 7) {
                    Text(s.extractorURLTitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                    HStack(spacing: 9) {
                        Image(systemName: "link")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.gmTextTertiary)
                        TextField(s.extractorURLPlaceholder, text: $vm.draftBaseURL)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .accentColor(.gmAccent)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .environment(\.layoutDirection, .leftToRight)
                            .multilineTextAlignment(.leading)
                        if !vm.draftBaseURL.isEmpty {
                            Button {
                                vm.draftBaseURL = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundColor(.gmTextTertiary)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmField))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.gmSeparator, lineWidth: 1)
                    )
                    .onChange(of: vm.draftBaseURL) { _ in vm.clearConnectionStateIfEdited() }
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text(s.extractorAPIKeyTitle)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                    HStack(spacing: 9) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.gmTextTertiary)
                        SecureField("API Key", text: $vm.draftAPIKey)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                            .accentColor(.gmAccent)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .environment(\.layoutDirection, .leftToRight)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmField))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.gmSeparator, lineWidth: 1)
                    )
                    .onChange(of: vm.draftAPIKey) { _ in vm.clearConnectionStateIfEdited() }
                }

                HStack(spacing: 10) {
                    Button {
                        Haptics.impact(.light)
                        vm.saveServerSettings()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.down.fill")
                            Text(s.saveServerURL).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(cornerRadius: 15, height: 46, tint: .gmAccent))

                    Button {
                        Haptics.impact(.light)
                        vm.testConnection()
                    } label: {
                        HStack(spacing: 6) {
                            if vm.connectionState == .testing {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .gmAccentBlue))
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                            }
                            Text(vm.connectionState == .testing ? s.testingConnection : s.testConnection)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(cornerRadius: 15, height: 46, tint: .gmAccentBlue))
                    .disabled(vm.connectionState == .testing)
                }

                connectionStatusView

                Text(s.extractorURLNote)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.gmTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var connectionStatusView: some View {
        switch vm.connectionState {
        case .idle:
            EmptyView()
        case .testing:
            HStack(spacing: 9) {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .gmAccentBlue))
                    .scaleEffect(0.75)
                Text(s.testingConnection)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmAccentBlue)
                Spacer(minLength: 0)
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.gmAccentBlue.opacity(0.1)))
        case .success(let message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.gmSuccess)
                    .padding(.top, 1)
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmSuccess)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.layoutDirection, settings.layoutDirection)
                Spacer(minLength: 0)
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.gmSuccess.opacity(0.1)))
        case .failure(let message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.gmDanger)
                    .padding(.top, 1)
                Text(message)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmDanger)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.gmDanger.opacity(0.1)))
        }
    }

    // MARK: - Downloads

    private var downloadsCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "arrow.down.circle.fill", title: s.downloadsSection, tint: .gmAccentBlue)

                VStack(alignment: .leading, spacing: 10) {
                    Text(s.defaultQualityLabel)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                    LazyVGrid(columns: qualityColumns, spacing: 10) {
                        ForEach(VideoQuality.allCases) { quality in
                            defaultQualityChip(quality)
                        }
                    }
                }

                Divider().background(Color.gmSeparator)

                toggleRow(
                    icon: "wifi",
                    tint: .gmWarning,
                    title: s.wifiOnlyLabel,
                    subtitle: s.wifiOnlySubtitle,
                    isOn: Binding(
                        get: { settings.wifiOnly },
                        set: { newValue in
                            Haptics.selection()
                            settings.wifiOnly = newValue
                        }
                    )
                )

                toggleRow(
                    icon: "doc.on.clipboard.fill",
                    tint: .gmAccent,
                    title: s.autoPasteLabel,
                    subtitle: s.autoPasteSubtitle,
                    isOn: Binding(
                        get: { settings.autoPaste },
                        set: { newValue in
                            Haptics.selection()
                            settings.autoPaste = newValue
                        }
                    )
                )

                toggleRow(
                    icon: "photo.fill",
                    tint: .gmSuccess,
                    title: s.autoSaveLabel,
                    subtitle: s.autoSaveSubtitle,
                    isOn: Binding(
                        get: { settings.autoSavePhotos },
                        set: { newValue in
                            Haptics.selection()
                            settings.autoSavePhotos = newValue
                        }
                    )
                )
            }
        }
    }

    private func defaultQualityChip(_ quality: VideoQuality) -> some View {
        let selected = settings.defaultQuality == quality
        return Button {
            guard settings.defaultQuality != quality else { return }
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.18)) {
                settings.defaultQuality = quality
            }
        } label: {
            HStack(spacing: 6) {
                Text(quality.rawValue)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .foregroundColor(selected ? .white : .gmTextPrimary)
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.gmField)
                    if selected {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.gmGradient)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.2) : Color.gmSeparator, lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    private func toggleRow(icon: String, tint: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.gmTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.gmTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: .gmAccent))
        }
        .padding(.vertical, 2)
    }

    // MARK: - Storage

    private var storageCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "internaldrive.fill", title: s.storageSection, tint: .gmAccentBlue)

                VStack(spacing: 12) {
                    storageRow(
                        icon: "folder.fill",
                        tint: .gmAccent,
                        title: s.storageUsedLabel,
                        value: ByteFormatter.string(bytes: vm.libraryBytes, language: settings.language)
                    )
                    storageRow(
                        icon: "sparkles",
                        tint: .gmAccentBlue,
                        title: s.cacheSizeLabel,
                        value: ByteFormatter.string(bytes: vm.cacheBytes, language: settings.language)
                    )
                    if vm.isCalculatingStorage {
                        HStack(spacing: 8) {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .gmAccent))
                                .scaleEffect(0.7)
                            Text(s.calculating)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.gmTextTertiary)
                            Spacer(minLength: 0)
                        }
                    }
                }

                Divider().background(Color.gmSeparator)

                Button {
                    Haptics.impact(.light)
                    vm.requestClearCache()
                } label: {
                    HStack(spacing: 11) {
                        ZStack {
                            if vm.isClearingCache {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .gmDanger))
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.gmDanger)
                            }
                        }
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.gmDanger.opacity(0.12)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.clearCache)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(.gmDanger)
                            Text(s.clearCacheSubtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.gmTextTertiary)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.gmTextTertiary)
                            .environment(\.layoutDirection, settings.language.layoutDirection)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(vm.isClearingCache)
                .opacity(vm.isClearingCache ? 0.65 : 1)
            }
        }
    }

    private func storageRow(icon: String, tint: Color, title: String, value: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.13)))
            Text(title)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.gmTextPrimary)
            Spacer(minLength: 6)
            Text(value)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundColor(tint)
        }
    }

    // MARK: - Welcome

    private var welcomeCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "hand.wave.fill", title: s.welcomeSection, tint: .gmAccent)
                Button {
                    vm.reshowWelcome()
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.gmAccent)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.gmAccent.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.reshowWelcomeLabel)
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(.gmTextPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(s.reshowWelcomeSubtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.gmTextTertiary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "arrow.up.left.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.gmAccent)
                            .environment(\.layoutDirection, settings.language.layoutDirection)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    // MARK: - About

    private var aboutCard: some View {
        GlassCard(cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                sectionHeader(icon: "info.circle.fill", title: s.aboutSection, tint: .gmAccentBlue)

                HStack(spacing: 13) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .fill(Color.gmGradient)
                            .frame(width: 52, height: 52)
                            .shadow(color: Color.gmAccent.opacity(0.35), radius: 12, x: 0, y: 6)
                        Image(systemName: "play.fill")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundColor(.white)
                            .offset(x: 1)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.appName)
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundColor(.gmTextPrimary)
                        Text("\(s.versionLabel) \(AppConfig.version) (\(AppConfig.build))")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(.gmTextSecondary)
                    }
                    Spacer(minLength: 0)
                }

                Text(s.aboutText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.gmTextSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().background(Color.gmSeparator)

                Text(s.developersLabel)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.gmTextSecondary)

                developerRow(
                    role: s.primaryDeveloper,
                    handle: AppConfig.developerPrimaryHandle,
                    url: AppConfig.developerPrimaryURL,
                    icon: "crown.fill",
                    tint: .gmAccent
                )
                developerRow(
                    role: s.secondaryDeveloper,
                    handle: AppConfig.developerSecondaryHandle,
                    url: AppConfig.developerSecondaryURL,
                    icon: "bolt.fill",
                    tint: .gmAccentBlue
                )

                Text(s.madeWithLove + " • " + s.welcomeBadge)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmTextTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
            }
        }
    }

    private func developerRow(role: String, handle: String, url: URL, icon: String, tint: Color) -> some View {
        Button {
            Haptics.impact(.medium)
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [tint, tint.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(role)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.gmTextSecondary)
                    Text(handle)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                        .environment(\.layoutDirection, .leftToRight)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(tint.opacity(0.9)))
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.gmField)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(tint.opacity(0.25), lineWidth: 1)
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("\(role): \(handle)")
    }

    // MARK: - Shared bits

    private func sectionHeader(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(0.14)))
            Text(title)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundColor(.gmTextPrimary)
            Spacer(minLength: 0)
        }
    }
}
