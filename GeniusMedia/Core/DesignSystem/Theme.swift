import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: value).scanHexInt64(&rgb)
        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255
        let b = CGFloat(rgb & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }

    static func gm(light: String, dark: String) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        }
    }
}

extension Color {
    static let gmBgStart = Color(UIColor.gm(light: "#F7F6FF", dark: "#090814"))
    static let gmBgEnd = Color(UIColor.gm(light: "#EEF2FF", dark: "#14102E"))
    static let gmCard = Color(UIColor.gm(light: "#FFFFFF", dark: "#1E193B"))
    static let gmCardElevated = Color(UIColor.gm(light: "#FFFFFF", dark: "#27214A"))
    static let gmField = Color(UIColor.gm(light: "#F3F1FF", dark: "#15112E"))
    static let gmAccent = Color(UIColor.gm(light: "#6D28D9", dark: "#8B5CF6"))
    static let gmAccentSoft = Color(UIColor.gm(light: "#EDE9FE", dark: "#2C2158"))
    static let gmAccentBlue = Color(UIColor.gm(light: "#2563EB", dark: "#38BDF8"))
    static let gmAccentBlueSoft = Color(UIColor.gm(light: "#DBEAFE", dark: "#13324A"))
    static let gmTextPrimary = Color(UIColor.gm(light: "#17153A", dark: "#F8FAFC"))
    static let gmTextSecondary = Color(UIColor.gm(light: "#5B5B7A", dark: "#A5B4CF"))
    static let gmTextTertiary = Color(UIColor.gm(light: "#8A8AA3", dark: "#7480A0"))
    static let gmSeparator = Color(UIColor.gm(light: "#E7E5F5", dark: "#332C5C"))
    static let gmSuccess = Color(UIColor.gm(light: "#059669", dark: "#34D399"))
    static let gmDanger = Color(UIColor.gm(light: "#DC2626", dark: "#FB7185"))
    static let gmWarning = Color(UIColor.gm(light: "#D97706", dark: "#FBBF24"))
    static let gmOnAccent = Color.white

    static let gmGradient = LinearGradient(
        colors: [.gmAccent, .gmAccentBlue],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let gmGradientHorizontal = LinearGradient(
        colors: [.gmAccent, .gmAccentBlue],
        startPoint: .leading,
        endPoint: .trailing
    )
}

/// Full-screen background using the exact dark/light palettes of Genius Media.
struct GeniusBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(hex: "#090814"), Color(hex: "#14102E")]
                    : [Color(hex: "#F7F6FF"), Color(hex: "#EEF2FF")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            // In an overlay so the oversized circles don't affect the layout.
            .overlay(
                ZStack {
                    glow(Color.gmAccent.opacity(colorScheme == .dark ? 0.22 : 0.12))
                        .offset(x: -150, y: -280)
                    glow(Color.gmAccentBlue.opacity(colorScheme == .dark ? 0.16 : 0.10))
                        .offset(x: 160, y: 320)
                }
            )
        }
        .ignoresSafeArea()
    }

    private func glow(_ color: Color) -> some View {
        Circle()
            .fill(RadialGradient(gradient: Gradient(colors: [color, color.opacity(0)]), center: .center, startRadius: 0, endRadius: 250))
            .frame(width: 500, height: 500)
    }
}

extension Color {
    init(hex: String) {
        self.init(UIColor(hex: hex))
    }
}
