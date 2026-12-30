import SwiftUI
import UIKit

/// Standalone welcome window. Safe to replace or restyle without touching the rest of the app.
struct WelcomeView: View {
    @EnvironmentObject private var settings: AppSettings
    @AppStorage("hideWelcomeScreen") private var hideWelcomeScreen: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    let onEnter: () -> Void

    @State private var appeared = false
    @State private var glowPulse = false

    private var s: L10n { settings.strings }

    var body: some View {
        ZStack {
            GeniusBackground()

            Circle()
                .fill(Color.gmAccent.opacity(colorScheme == .dark ? 0.24 : 0.14))
                .frame(width: 280, height: 280)
                .blur(radius: 70)
                .offset(x: 120, y: -300)
                .scaleEffect(glowPulse ? 1.12 : 0.9)
                .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: glowPulse)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    dhikrHeader
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : -18)

                    brandBlock
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 16)

                    languageSwitcher
                        .opacity(appeared ? 1 : 0)

                    developersSection
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 18)

                    bottomControls
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 22)

                    Text("Genius Media v\(AppConfig.version) (\(AppConfig.build))")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.gmTextTertiary)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 22)
                .padding(.top, 34)
                .padding(.bottom, 30)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            glowPulse = true
            withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(0.05)) {
                appeared = true
            }
        }
    }

    // MARK: - Sections

    private var dhikrHeader: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.gmAccent.opacity(0.16))
                    .frame(width: 54, height: 54)
                Image(systemName: "sparkles")
                    .font(.system(size: 23, weight: .bold))
                    .foregroundColor(.gmAccentBlue)
            }
            .overlay(
                Circle()
                    .stroke(Color.gmAccentBlue.opacity(0.3), lineWidth: 1)
                    .frame(width: 64, height: 64)
            )

            Text(s.rememberAllah)
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundColor(.clear)
                .background(Color.gmGradient)
                .mask(Text(s.rememberAllah).font(.system(size: 40, weight: .heavy, design: .rounded)))
                .accessibilityAddTraits(.isHeader)

            Text(s.welcomeDhikr)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.gmTextSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var brandBlock: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.gmGradient)
                        .frame(width: 56, height: 56)
                        .shadow(color: Color.gmAccent.opacity(0.42), radius: 16, x: 0, y: 8)
                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                        .offset(x: 1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Genius Media")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                    Text("جينيوس ميديا")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.gmAccentBlue)
                }
            }

            Text(s.welcomeTagline)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.gmTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            BadgePill(text: s.welcomeBadge, color: .gmAccent, icon: "checkmark.seal.fill")
        }
        .padding(.top, 2)
    }

    private var languageSwitcher: some View {
        HStack(spacing: 6) {
            languageButton(title: s.saudiArabic, language: .arabic, icon: "textformat")
            languageButton(title: "English", language: .english, icon: "globe")
        }
        .padding(5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.gmCard)
        )
        .overlay(Capsule(style: .continuous).stroke(Color.gmSeparator, lineWidth: 1))
    }

    private func languageButton(title: String, language: AppLanguage, icon: String) -> some View {
        let selected = settings.language == language
        return Button {
            guard settings.language != language else { return }
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.22)) {
                settings.language = language
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 13, weight: .bold, design: .rounded))
            }
            .foregroundColor(selected ? .white : .gmTextSecondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                ZStack {
                    if selected {
                        Capsule(style: .continuous).fill(Color.gmGradient)
                    }
                }
            )
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var developersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(s.developersLabel)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.gmTextSecondary)
                .padding(.horizontal, 4)

            developerCard(
                role: s.primaryDeveloper,
                handle: AppConfig.developerPrimaryHandle,
                url: AppConfig.developerPrimaryURL,
                icon: "crown.fill",
                tint: .gmAccent,
                highlight: true
            )
            developerCard(
                role: s.secondaryDeveloper,
                handle: AppConfig.developerSecondaryHandle,
                url: AppConfig.developerSecondaryURL,
                icon: "bolt.fill",
                tint: .gmAccentBlue,
                highlight: false
            )
        }
    }

    private func developerCard(role: String, handle: String, url: URL, icon: String, tint: Color, highlight: Bool) -> some View {
        Button {
            Haptics.impact(.medium)
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.9), tint.opacity(0.55)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 50, height: 50)
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(.white)
                }
                .shadow(color: tint.opacity(0.35), radius: 10, x: 0, y: 5)

                VStack(alignment: .leading, spacing: 3) {
                    Text(role)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                    Text(handle)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundColor(.gmTextPrimary)
                        .environment(\.layoutDirection, .leftToRight)
                    Text(s.telegramHint)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.gmTextTertiary)
                }

                Spacer(minLength: 4)

                Image(systemName: "paperplane.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(tint.opacity(0.9)))
            }
            .padding(15)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.gmCard)
                    .shadow(color: (highlight ? tint : Color.black).opacity(colorScheme == .dark ? 0.25 : 0.08), radius: 16, x: 0, y: 8)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [tint.opacity(highlight ? 0.55 : 0.3), Color.white.opacity(colorScheme == .dark ? 0.08 : 0.4)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: highlight ? 1.4 : 1
                    )
            )
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("\(role): \(handle)")
    }

    private var bottomControls: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.gmAccent)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.gmAccent.opacity(0.14)))
                Text(s.hideWelcome)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(.gmTextPrimary)
                Spacer(minLength: 6)
                Toggle("", isOn: $hideWelcomeScreen)
                    .labelsHidden()
                    .toggleStyle(SwitchToggleStyle(tint: .gmAccent))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.gmCard.opacity(colorScheme == .dark ? 0.75 : 0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.gmSeparator, lineWidth: 1)
            )

            Button {
                Haptics.notify(.success)
                onEnter()
            } label: {
                HStack(spacing: 10) {
                    Text(s.enterApp)
                    Image(systemName: "arrow.left.circle.fill")
                        .font(.system(size: 20, weight: .bold))
                        .environment(\.layoutDirection, settings.language.layoutDirection)
                }
            }
            .buttonStyle(GradientButtonStyle(cornerRadius: 20, height: 58))

            Text(s.homeBadge + " • " + s.telegramHint)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.gmTextTertiary)
                .multilineTextAlignment(.center)
        }
    }
}
