import SwiftUI
import Combine

final class AppSettings: ObservableObject {
    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: AppDefaults.languageKey)
            sharedDefaults?.set(language.rawValue, forKey: AppDefaults.languageKey)
        }
    }
    @Published var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: AppDefaults.themeKey) }
    }
    @Published var defaultQuality: VideoQuality {
        didSet { UserDefaults.standard.set(defaultQuality.rawValue, forKey: AppDefaults.qualityKey) }
    }
    @Published var wifiOnly: Bool {
        didSet { UserDefaults.standard.set(wifiOnly, forKey: AppDefaults.wifiOnlyKey) }
    }
    @Published var autoPaste: Bool {
        didSet { UserDefaults.standard.set(autoPaste, forKey: AppDefaults.autoPasteKey) }
    }
    @Published var autoSavePhotos: Bool {
        didSet { UserDefaults.standard.set(autoSavePhotos, forKey: AppDefaults.autoSavePhotosKey) }
    }
    @Published var extractorBaseURL: String {
        didSet { UserDefaults.standard.set(extractorBaseURL, forKey: AppDefaults.extractorBaseURLKey) }
    }
    @Published var extractorAPIKey: String {
        didSet { UserDefaults.standard.set(extractorAPIKey, forKey: AppDefaults.extractorAPIKeyKey) }
    }

    private let sharedDefaults = UserDefaults(suiteName: AppConfig.appGroupIdentifier)

    var strings: L10n { L10n(language: language) }
    var locale: Locale { language.locale }
    var layoutDirection: LayoutDirection { language.layoutDirection }
    var preferredColorScheme: ColorScheme? { theme.colorScheme }

    init() {
        let defaults = UserDefaults.standard
        language = AppLanguage(rawValue: defaults.string(forKey: AppDefaults.languageKey) ?? "") ?? .arabic
        theme = AppTheme(rawValue: defaults.string(forKey: AppDefaults.themeKey) ?? "") ?? .system
        defaultQuality = VideoQuality(rawValue: defaults.string(forKey: AppDefaults.qualityKey) ?? "") ?? .fullHD
        wifiOnly = defaults.bool(forKey: AppDefaults.wifiOnlyKey)
        autoPaste = defaults.object(forKey: AppDefaults.autoPasteKey) as? Bool ?? true
        autoSavePhotos = defaults.object(forKey: AppDefaults.autoSavePhotosKey) as? Bool ?? true
        extractorBaseURL = defaults.string(forKey: AppDefaults.extractorBaseURLKey) ?? AppConfig.defaultExtractorBaseURL
        extractorAPIKey = defaults.string(forKey: AppDefaults.extractorAPIKeyKey) ?? ""
        // Keep the Share Extension language in sync with the app.
        sharedDefaults?.set(language.rawValue, forKey: AppDefaults.languageKey)
    }

    /// Returns a clean https/http base URL without trailing slash, or nil if invalid.
    /// The built-in server wins over anything saved by an earlier version.
    var extractorBaseURLValue: URL? {
        Self.normalizeBaseURL(AppConfig.defaultExtractorBaseURL) ?? Self.normalizeBaseURL(extractorBaseURL)
    }

    var trimmedAPIKey: String? {
        let builtIn = AppConfig.defaultExtractorAPIKey
        let value = builtIn.isEmpty ? extractorAPIKey.trimmingCharacters(in: .whitespacesAndNewlines) : builtIn
        return value.isEmpty ? nil : value
    }

    static func normalizeBaseURL(_ raw: String) -> URL? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") { value.removeLast() }
        guard !value.isEmpty,
              let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty,
              let url = components.url else { return nil }
        return url
    }

    @discardableResult
    func saveExtractorSettings(baseURL: String, apiKey: String) -> Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.normalizeBaseURL(trimmed) != nil else { return false }
        extractorBaseURL = trimmed
        extractorAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return true
    }
}
