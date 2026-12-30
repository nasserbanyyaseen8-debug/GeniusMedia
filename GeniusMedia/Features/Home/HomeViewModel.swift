import Foundation
import Combine
import UIKit

enum ResolvedSource: Equatable {
    case direct(LinkInfo)
    case extracted(ExtractorInfo)
}

enum LinkCheckState: Equatable {
    case idle
    case checking
    case resolved(ResolvedSource)
    case failed(LinkFailure)
}

final class HomeViewModel: ObservableObject {
    @Published var urlText: String = ""
    @Published private(set) var linkState: LinkCheckState = .idle
    @Published var selection: DownloadSelection
    @Published var toast: ToastMessage?

    let settings: AppSettings
    let router: AppRouter
    let downloads: DownloadManager
    let inbox: SharedInboxService

    private let inspector = LinkInspector()
    private let extractor = ExtractorService()
    private var cancellables = Set<AnyCancellable>()
    private var extractCancellable: AnyCancellable?
    private var inspectToken = UUID()
    private var toastWork: DispatchWorkItem?
    private var lastInspectedText = ""
    private var autoPastedText: String?

    init(settings: AppSettings, router: AppRouter, downloads: DownloadManager, inbox: SharedInboxService) {
        self.settings = settings
        self.router = router
        self.downloads = downloads
        self.inbox = inbox
        self.selection = DownloadSelection(quality: settings.defaultQuality, format: .mp4, mode: .videoWithAudio)

        $urlText
            .removeDuplicates()
            .debounce(for: .milliseconds(550), scheduler: RunLoop.main)
            .sink { [weak self] text in
                guard let self = self, text != self.lastInspectedText else { return }
                self.inspect(text: text)
            }
            .store(in: &cancellables)

        inbox.$inboxVersion
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.adoptPendingLinkIfIdle() }
            .store(in: &cancellables)

        settings.$defaultQuality
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] quality in
                guard let self = self, self.urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                self.selection.quality = quality
            }
            .store(in: &cancellables)
    }

    // MARK: - Lifecycle & clipboard

    func onAppear() {
        // A link shared into the app wins over whatever sits in the clipboard.
        adoptPendingLinkIfIdle()
        if !router.didAutoPasteThisSession {
            router.didAutoPasteThisSession = true
            if settings.autoPaste, urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pasteFromClipboard(automatic: true)
            }
        }
    }

    func pasteFromClipboard(automatic: Bool = false) {
        let s = settings.strings
        let raw = UIPasteboard.general.string ?? ""
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if !automatic { showToast(s.clipboardEmpty, style: .info) }
            return
        }
        guard let url = LinkExtractor.firstURL(in: raw) else {
            if !automatic { showToast(s.clipboardNoLink, style: .info) }
            return
        }
        urlText = url.absoluteString
        if automatic { autoPastedText = urlText }
        showToast(automatic ? s.autoPasteSuccess : s.pasteSuccess, style: .info)
        Haptics.impact(.light)
    }

    func adoptPendingLinkIfIdle() {
        let current = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard current.isEmpty || urlText == lastInspectedText || urlText == autoPastedText else { return }
        guard let next = inbox.consumeNextLink() else { return }
        urlText = next
    }

    // MARK: - Link inspection

    func retryInspection() {
        lastInspectedText = ""
        inspect(text: urlText)
    }

    func inspect(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lastInspectedText = trimmed
        let token = UUID()
        inspectToken = token
        extractCancellable?.cancel()
        extractCancellable = nil

        guard !trimmed.isEmpty else {
            linkState = .idle
            return
        }
        guard let url = LinkExtractor.normalizedURL(from: trimmed) else {
            linkState = .failed(.invalidURL)
            return
        }
        linkState = .checking

        let base = settings.extractorBaseURLValue
        if ExtractorService.isKnownSocialURL(url) {
            guard let baseURL = base else {
                fail(.noExtractorServer, token: token)
                return
            }
            extract(url: url, baseURL: baseURL, token: token)
            return
        }

        // Unknown host: probe as direct media first, fall back to the Extractor API.
        inspector.inspect(url) { [weak self] result in
            guard let self = self, self.inspectToken == token else { return }
            switch result {
            case .success(let info):
                self.linkState = .resolved(.direct(info))
                self.ensureValidSelectionForSource()
                Haptics.notify(.success)
            case .failure(let error):
                if let baseURL = base {
                    self.extract(url: url, baseURL: baseURL, token: token)
                } else {
                    switch error {
                    case .invalidURL:
                        self.fail(.invalidURL, token: token)
                    case .notDirectMedia:
                        self.fail(.noExtractorServer, token: token)
                    case .httpStatus(let status):
                        self.fail(.directHTTP(status), token: token)
                    case .network(let message):
                        self.fail(.directNetwork(message), token: token)
                    }
                }
            }
        }
    }

    private func extract(url: URL, baseURL: URL, token: UUID) {
        extractCancellable = extractor.extract(url: url, baseURL: baseURL, apiKey: settings.trimmedAPIKey)
            .receive(on: RunLoop.main)
            .sink(receiveCompletion: { [weak self] completion in
                guard let self = self, self.inspectToken == token else { return }
                if case .failure(let error) = completion {
                    self.fail(.extractor(error), token: token)
                }
            }, receiveValue: { [weak self] info in
                guard let self = self, self.inspectToken == token else { return }
                self.linkState = .resolved(.extracted(info))
                self.ensureValidSelectionForSource()
                Haptics.notify(.success)
            })
    }

    private func fail(_ failure: LinkFailure, token: UUID) {
        guard inspectToken == token else { return }
        linkState = .failed(failure)
        Haptics.notify(.error)
    }

    /// Whether a full selection (mode + format + quality) can be produced for the resolved source.
    private func isAvailable(_ candidate: DownloadSelection) -> Bool {
        guard candidate.isValidCombination else { return false }
        switch source {
        case .none:
            return true
        case .direct(let info):
            return MediaProcessor.plan(sourceExtension: info.fileExtension, mimeType: info.mimeType, selection: candidate) != .unsupported
        case .extracted(let info):
            return info.variant(for: candidate) != nil
        }
    }

    /// Picks the best valid mode/format/quality for whichever source just resolved.
    /// Audio-only sources (or sources without any usable video format) switch to audio mode,
    /// preferring M4A and falling back to MP3.
    private func ensureValidSelectionForSource() {
        guard source != nil else { return }

        // 1. If nothing in the current mode works, try the other mode(s) before giving up.
        let currentModeWorks = selection.mode.formats.contains { format in
            var candidate = selection
            candidate.format = format
            return isAvailable(candidate)
        }
        if !currentModeWorks {
            let fallbackModes: [DownloadMode] = selection.mode == .videoWithAudio ? [.audioOnly, .videoWithAudio] : [.videoWithAudio, .audioOnly]
            var switched = false
            for mode in fallbackModes {
                if let format = mode.formats.first(where: { format in
                    var candidate = selection
                    candidate.mode = mode
                    candidate.format = format
                    return isAvailable(candidate)
                }) {
                    selection.mode = mode
                    selection.format = format
                    switched = true
                    break
                }
            }
            if !switched {
                selection.normalize()
                return
            }
        }

        // 2. Audio-only mode: quality is irrelevant; prefer the first available audio format (M4A, then MP3).
        if selection.mode == .audioOnly {
            if selection.format.mode != .audioOnly || !isAvailable(selection) {
                if let alternative = selection.mode.formats.first(where: { format in
                    var candidate = selection
                    candidate.format = format
                    return isAvailable(candidate)
                }) {
                    selection.format = alternative
                }
            }
            selection.normalize()
            return
        }

        // 3. Video + audio mode: make sure the format is usable, then clamp to the nearest available quality.
        if selection.format.mode != .videoWithAudio || !isFormatAvailable(selection.format) {
            if let alternative = selection.mode.formats.first(where: { isFormatAvailable($0) }) {
                selection.format = alternative
            }
        }
        selection.normalize()
        adjustQualityIfNeeded()
    }

    private func adjustQualityIfNeeded() {
        guard selection.mode == .videoWithAudio, let info = extractedInfo else { return }
        var current = selection
        if info.variant(for: current) != nil { return }
        let ordered = VideoQuality.allCases.sorted {
            abs($0.maxHeight - selection.quality.maxHeight) < abs($1.maxHeight - selection.quality.maxHeight)
        }
        for quality in ordered {
            current.quality = quality
            if info.variant(for: current) != nil {
                selection.quality = quality
                return
            }
        }
    }

    // MARK: - Selection

    func selectMode(_ mode: DownloadMode) {
        selection.mode = mode
        if selection.format.mode != mode || !isFormatAvailable(selection.format) {
            selection.format = mode.formats.first(where: { isFormatAvailable($0) }) ?? mode.formats.first ?? .mp4
        }
        selection.normalize()
        adjustQualityIfNeeded()
    }

    func selectFormat(_ format: MediaFormat) {
        guard format.mode == selection.mode else { return }
        selection.format = format
        selection.normalize()
        adjustQualityIfNeeded()
    }

    func selectQuality(_ quality: VideoQuality) {
        guard isQualityAvailable(quality) else { return }
        selection.quality = quality
    }

    func isQualityAvailable(_ quality: VideoQuality) -> Bool {
        guard selection.mode == .videoWithAudio else { return false }
        switch source {
        case .none, .direct:
            return true
        case .extracted(let info):
            var candidate = selection
            candidate.quality = quality
            return info.variant(for: candidate) != nil
        }
    }

    func isFormatAvailable(_ format: MediaFormat) -> Bool {
        guard format.mode == selection.mode else { return false }
        var candidate = selection
        candidate.format = format
        switch source {
        case .none:
            return true
        case .direct(let info):
            return MediaProcessor.plan(sourceExtension: info.fileExtension, mimeType: info.mimeType, selection: candidate) != .unsupported
        case .extracted(let info):
            if format.isAudio { return info.variant(for: candidate) != nil }
            return VideoQuality.allCases.contains { quality in
                candidate.quality = quality
                return info.variant(for: candidate) != nil
            }
        }
    }

    var source: ResolvedSource? {
        if case .resolved(let source) = linkState { return source }
        return nil
    }

    var isChecking: Bool {
        if case .checking = linkState { return true }
        return false
    }

    var directInfo: LinkInfo? {
        if case .resolved(.direct(let info)) = linkState { return info }
        return nil
    }

    var extractedInfo: ExtractorInfo? {
        if case .resolved(.extracted(let info)) = linkState { return info }
        return nil
    }

    var directPlan: MediaPlan? {
        guard let info = directInfo else { return nil }
        return MediaProcessor.plan(sourceExtension: info.fileExtension, mimeType: info.mimeType, selection: selection)
    }

    var selectedVariant: ExtractorVariant? {
        guard let info = extractedInfo else { return nil }
        return info.variant(for: selection)
    }

    var canStart: Bool {
        if let _ = directPlan {
            return directPlan != .unsupported
        }
        if extractedInfo != nil {
            return selectedVariant != nil
        }
        return false
    }

    var planNote: String? {
        let s = settings.strings
        if let source = source {
            switch source {
            case .extracted:
                if selectedVariant == nil { return s.optionUnavailable }
                return s.extractingNote
            case .direct:
                switch directPlan ?? .unsupported {
                case .passthrough: return s.compatibilityPassthrough
                case .videoMP4: return s.compatibilityMp4
                case .audioM4A: return s.compatibilityM4a
                case .unsupported: return s.compatibilityUnsupported
                }
            }
        }
        return nil
    }

    var extractedDurationText: String? {
        guard let info = extractedInfo, let duration = info.duration, duration > 0 else { return nil }
        return settings.strings.duration(duration)
    }

    func failureMessage(_ failure: LinkFailure) -> String {
        let s = settings.strings
        switch failure {
        case .empty: return s.errEmptyLink
        case .invalidURL: return s.errInvalidLink
        case .notDirect: return s.errNotDirect
        case .noExtractorServer: return s.errNoServer
        case .directNetwork: return s.errNetwork
        case .directHTTP(let status): return "\(s.errHTTPStatus) (\(status))"
        case .extractor(let error):
            switch error {
            case .notConfigured, .invalidBaseURL: return s.errNoServer
            case .invalidURL: return s.errInvalidLink
            case .network: return s.errServerUnreachable
            case .invalidResponse, .decoding: return s.errServerRejected
            case .http(_, let code, let message):
                return extractorFailureMessage(code: code, message: message, s: s)
            case .server(let code, let message):
                return extractorFailureMessage(code: code, message: message, s: s)
            }
        }
    }

    private func extractorFailureMessage(code: String?, message: String?, s: L10n) -> String {
        let codeValue = (code ?? "").lowercased()
        switch codeValue {
        case "unauthorized":
            return s.errUnauthorized
        case "private_or_login_required", "login_required", "private_content", "members_only":
            return s.errPrivateContent
        case "protected_content", "age_restricted", "age_restricted_content", "protected":
            return s.errProtectedContent
        case "geo_blocked", "geo_restricted":
            return s.errGeoBlocked
        case "content_unavailable", "video_unavailable", "not_found", "removed", "copyright":
            return s.errContentUnavailable
        case "unsupported_url", "unsupported_site", "unsupported":
            return s.errUnsupportedSite
        default:
            if let message = message, !message.isEmpty {
                return s.errExtractorDetail(String(message.prefix(140)))
            }
            return s.errServerRejected
        }
    }

    // MARK: - Start download

    func startDownload() {
        let s = settings.strings
        guard canStart else {
            if let note = planNote { showToast(note, style: .error) }
            return
        }
        let request: DownloadRequest
        switch source {
        case .direct(let info):
            guard let plan = directPlan, plan != .unsupported else { return }
            let processing: DownloadProcessing
            switch plan {
            case .passthrough: processing = .passthrough
            case .videoMP4: processing = .videoMP4
            case .audioM4A: processing = .audioM4A
            case .unsupported: return
            }
            request = DownloadRequest(
                originalURL: info.originalURL,
                downloadURL: info.finalURL,
                title: info.baseName,
                sourceExtension: info.fileExtension,
                selection: selection,
                processing: processing,
                origin: .direct,
                expectedFileSize: info.fileSize
            )
        case .extracted(let info):
            guard let variant = selectedVariant, let downloadURL = resolvedVariantURL(variant) else {
                showToast(s.optionUnavailable, style: .error)
                return
            }
            let original = info.webpageURL.flatMap { URL(string: $0) } ?? LinkExtractor.normalizedURL(from: urlText) ?? downloadURL
            request = DownloadRequest(
                originalURL: original,
                downloadURL: downloadURL,
                title: info.title,
                sourceExtension: selection.format.fileExtension,
                selection: selection,
                processing: .passthrough,
                origin: .extractor,
                expectedFileSize: variant.filesize
            )
        case .none:
            return
        }

        _ = downloads.enqueue(request)
        downloads.flashToast(ToastMessage(text: s.enqueuedSuccess, style: .success))
        Haptics.notify(.success)
        urlText = ""
        lastInspectedText = ""
        inspectToken = UUID()
        extractCancellable?.cancel()
        linkState = .idle
        router.selectedTab = .downloads
        adoptPendingLinkIfIdle()
    }

    private func resolvedVariantURL(_ variant: ExtractorVariant) -> URL? {
        guard let raw = URL(string: variant.downloadURL) else { return nil }
        if raw.scheme != nil, raw.host != nil { return raw }
        guard let base = settings.extractorBaseURLValue else { return nil }
        return URL(string: variant.downloadURL, relativeTo: base)?.absoluteURL
    }

    func openSettings() {
        router.selectedTab = .settings
    }

    func showToast(_ text: String, style: ToastMessage.Style) {
        toastWork?.cancel()
        let message = ToastMessage(text: text, style: style)
        toast = message
        let work = DispatchWorkItem { [weak self] in
            if self?.toast?.id == message.id { self?.toast = nil }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: work)
    }
}
