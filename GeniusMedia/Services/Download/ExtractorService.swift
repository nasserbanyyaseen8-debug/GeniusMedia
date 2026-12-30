import Foundation
import Combine

/// Client for the Genius Media Extractor API (FastAPI + yt-dlp + FFmpeg).
final class ExtractorService {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session = session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 90
            config.timeoutIntervalForResource = 100
            config.waitsForConnectivity = false
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: config)
        }
    }

    static let socialHosts: [String] = [
        "youtube.com", "youtu.be", "instagram.com", "tiktok.com", "x.com", "twitter.com", "t.co",
        "facebook.com", "fb.watch", "vimeo.com", "soundcloud.com", "snapchat.com", "threads.net",
        "twitch.tv", "dailymotion.com", "pinterest.com", "reddit.com", "redd.it", "music.apple.com"
    ]

    static func isKnownSocialURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return socialHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private func makeRequest(baseURL: URL, path: String, method: String, apiKey: String?, body: Data? = nil) -> URLRequest {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 90)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GeniusMedia-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if let apiKey = apiKey, !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        }
        if let body = body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func decodeError(data: Data, status: Int) -> ExtractorError {
        if let payload = try? JSONDecoder().decode(ExtractorErrorPayload.self, from: data), let code = payload.error?.code {
            return .server(code: code, message: payload.error?.message ?? "")
        }
        return .http(status: status, code: nil, message: String(data: data, encoding: .utf8).map { String($0.prefix(180)) })
    }

    private func mapNetworkError(_ error: Error) -> ExtractorError {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut: return .network("Timed out")
            case .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed: return .network("Cannot reach server")
            case .notConnectedToInternet, .networkConnectionLost: return .network("No internet connection")
            default: return .network(urlError.localizedDescription)
            }
        }
        return .network(error.localizedDescription)
    }

    /// POST /extract — returns metadata plus the full quality/format variant matrix.
    func extract(url: URL, baseURL: URL, apiKey: String?) -> AnyPublisher<ExtractorInfo, ExtractorError> {
        let payload: [String: String] = ["url": url.absoluteString]
        guard let body = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
            return Fail(error: ExtractorError.invalidURL).eraseToAnyPublisher()
        }
        let request = makeRequest(baseURL: baseURL, path: "extract", method: "POST", apiKey: apiKey, body: body)
        return session.dataTaskPublisher(for: request)
            .mapError { [weak self] error in self?.mapNetworkError(error) ?? .network(error.localizedDescription) }
            .tryMap { [weak self] output -> ExtractorInfo in
                guard let self = self else { throw ExtractorError.invalidResponse }
                guard let http = output.response as? HTTPURLResponse else { throw ExtractorError.invalidResponse }
                guard (200...299).contains(http.statusCode) else {
                    throw self.decodeError(data: output.data, status: http.statusCode)
                }
                do {
                    let info = try JSONDecoder().decode(ExtractorInfo.self, from: output.data)
                    guard info.ok else { throw ExtractorError.invalidResponse }
                    return info
                } catch let error as ExtractorError {
                    throw error
                } catch {
                    throw ExtractorError.decoding
                }
            }
            .mapError { error -> ExtractorError in
                if let extractorError = error as? ExtractorError { return extractorError }
                return .decoding
            }
            .eraseToAnyPublisher()
    }

    /// GET /health — used by Settings "Test connection".
    func testConnection(baseURL: URL, apiKey: String?) -> AnyPublisher<ExtractorHealth, ExtractorError> {
        let request = makeRequest(baseURL: baseURL, path: "health", method: "GET", apiKey: apiKey)
        return session.dataTaskPublisher(for: request)
            .mapError { [weak self] error in self?.mapNetworkError(error) ?? .network(error.localizedDescription) }
            .tryMap { [weak self] output -> ExtractorHealth in
                guard let self = self else { throw ExtractorError.invalidResponse }
                guard let http = output.response as? HTTPURLResponse else { throw ExtractorError.invalidResponse }
                guard (200...299).contains(http.statusCode) else {
                    throw self.decodeError(data: output.data, status: http.statusCode)
                }
                guard let health = try? JSONDecoder().decode(ExtractorHealth.self, from: output.data), health.status.lowercased() == "ok" else {
                    throw ExtractorError.decoding
                }
                return health
            }
            .mapError { error -> ExtractorError in
                if let extractorError = error as? ExtractorError { return extractorError }
                return .decoding
            }
            .eraseToAnyPublisher()
    }

    /// Builds a backend download URL directly. Normally the iOS app uses the
    /// `download_url` supplied by `/extract`, but this helper is useful for retries.
    static func downloadURL(baseURL: URL, sourceURL: URL, selection: DownloadSelection) -> URL? {
        var components = URLComponents(url: baseURL.appendingPathComponent("download"), resolvingAgainstBaseURL: false)
        let mode = selection.mode == .audioOnly ? "audio" : "video"
        components?.queryItems = [
            URLQueryItem(name: "url", value: sourceURL.absoluteString),
            URLQueryItem(name: "quality", value: selection.quality.rawValue),
            URLQueryItem(name: "format", value: selection.format.rawValue.lowercased()),
            URLQueryItem(name: "mode", value: mode)
        ]
        return components?.url
    }
}
