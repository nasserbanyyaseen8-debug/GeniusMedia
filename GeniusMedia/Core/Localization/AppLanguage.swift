import SwiftUI

/// The two languages supported by Genius Media. Arabic (Saudi) is the default.
enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case arabic = "ar"
    case english = "en"

    var id: String { rawValue }

    var locale: Locale {
        Locale(identifier: self == .arabic ? "ar_SA" : "en_US")
    }

    var layoutDirection: LayoutDirection {
        self == .arabic ? .rightToLeft : .leftToRight
    }

    var displayName: String {
        self == .arabic ? "السعودية" : "English"
    }
}

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case dark
    case light
    case system

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

enum AppDefaults {
    static let languageKey = "appLanguage"
    static let themeKey = "appTheme"
    static let qualityKey = "defaultQuality"
    static let wifiOnlyKey = "wifiOnly"
    static let autoPasteKey = "autoPaste"
    static let autoSavePhotosKey = "autoSavePhotos"
    static let hideWelcomeKey = "hideWelcomeScreen"
    static let extractorBaseURLKey = "extractorBaseURL"
    static let extractorAPIKeyKey = "extractorAPIKey"

    static func register() {
        UserDefaults.standard.register(defaults: [
            languageKey: AppLanguage.arabic.rawValue,
            themeKey: AppTheme.system.rawValue,
            qualityKey: VideoQuality.fullHD.rawValue,
            wifiOnlyKey: false,
            autoPasteKey: true,
            autoSavePhotosKey: true,
            hideWelcomeKey: false,
            extractorBaseURLKey: AppConfig.defaultExtractorBaseURL,
            extractorAPIKeyKey: ""
        ])
    }
}

enum AppConfig {
    static let appGroupIdentifier = "group.com.geniusmedia.app"
    static let backgroundSessionIdentifier = "com.geniusmedia.app.downloads"
    static let appName = "Genius Media"
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    static let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"

    /// Optional default injected through Info.plist (`EXTRACTOR_BASE_URL`).
    static var defaultExtractorBaseURL: String {
        let value = Bundle.main.object(forInfoDictionaryKey: "EXTRACTOR_BASE_URL") as? String ?? ""
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Key for the built-in server, from Info.plist (`EXTRACTOR_API_KEY`).
    static var defaultExtractorAPIKey: String {
        let value = Bundle.main.object(forInfoDictionaryKey: "EXTRACTOR_API_KEY") as? String ?? ""
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let developerPrimaryHandle = "@ffipa"
    static let developerPrimaryURL = URL(string: "https://t.me/ffipaa")!
    static let developerSecondaryHandle = "@qqd_3"
    static let developerSecondaryURL = URL(string: "https://t.me/qqd_3")!
}
