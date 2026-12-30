import Foundation

/// Extracts the first http/https URL from arbitrary text (clipboard, shared text, etc.).
enum LinkExtractor {
    static func firstURL(in text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = normalizedURL(from: trimmed) { return direct }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        guard let match = detector.firstMatch(in: trimmed, options: [], range: range), let url = match.url else { return nil }
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    /// Accepts "https://host/path", bare "host/path" and URLs inside text.
    static func normalizedURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace }) else { return nil }
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty {
            return url
        }
        if !trimmed.contains("://"), trimmed.contains("."), let url = URL(string: "https://" + trimmed), let host = url.host, !host.isEmpty {
            return url
        }
        return nil
    }
}

struct LinkInfo: Equatable {
    let originalURL: URL
    let finalURL: URL
    let suggestedFileName: String
    let baseName: String
    let fileExtension: String
    let mimeType: String?
    let fileSize: Int64?
    let supportsRanges: Bool
}

enum LinkInspectionError: Error, Equatable {
    case invalidURL
    case network(String)
    case httpStatus(Int)
    case notDirectMedia
}

private struct ProbeResponse {
    let response: HTTPURLResponse
    let finalURL: URL
}

/// Probes direct media links using HEAD with a range-GET fallback.
/// Range GET is cancelled as soon as response headers arrive, so large files are never fetched.
final class LinkInspector {
    private var probes: [UUID: LinkProbeOperation] = [:]

    static let nativeVideoExtensions: Set<String> = ["mp4", "mov", "m4v", "3gp", "mpg", "mpeg", "ts", "m2ts"]
    static let nativeAudioExtensions: Set<String> = ["mp3", "m4a", "wav", "aac", "aiff", "aif", "caf", "flac"]
    static let mkvExtensions: Set<String> = ["mkv"]
    static let directPassthroughExtensions: Set<String> = ["mp4", "mkv", "m4a", "mp3"]
    static let allKnownMediaExtensions: Set<String> = nativeVideoExtensions.union(nativeAudioExtensions).union(mkvExtensions).union(["webm", "avi", "wmv", "flv", "ogg", "opus", "wma"])

    static func mimeExtension(for mime: String) -> String? {
        switch mime {
        case "video/mp4": return "mp4"
        case "video/x-matroska", "video/matroska": return "mkv"
        case "video/quicktime": return "mov"
        case "video/x-m4v": return "m4v"
        case "video/webm": return "webm"
        case "video/x-msvideo": return "avi"
        case "video/mp2t": return "ts"
        case "video/mpeg": return "mpeg"
        case "audio/mpeg", "audio/mp3": return "mp3"
        case "audio/mp4", "audio/x-m4a", "audio/m4a": return "m4a"
        case "audio/wav", "audio/x-wav", "audio/wave": return "wav"
        case "audio/aac", "audio/x-aac": return "aac"
        case "audio/flac", "audio/x-flac": return "flac"
        case "audio/ogg": return "ogg"
        case "audio/opus": return "opus"
        case "audio/aiff", "audio/x-aiff": return "aiff"
        default: return nil
        }
    }

    func inspect(_ rawURL: URL, completion: @escaping (Result<LinkInfo, LinkInspectionError>) -> Void) {
        guard let scheme = rawURL.scheme?.lowercased(), scheme == "http" || scheme == "https", let host = rawURL.host, !host.isEmpty else {
            completion(.failure(.invalidURL))
            return
        }
        let token = UUID()
        let operation = LinkProbeOperation(url: rawURL) { [weak self] result in
            guard let self = self else { return }
            self.probes.removeValue(forKey: token)
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let probe):
                switch Self.parse(probe: probe, originalURL: rawURL) {
                case .success(let info): completion(.success(info))
                case .failure(let error): completion(.failure(error))
                }
            }
        }
        probes[token] = operation
        operation.start()
    }

    func cancelAll() {
        probes.values.forEach { $0.cancel() }
        probes.removeAll()
    }

    private static func parse(probe: ProbeResponse, originalURL: URL) -> Result<LinkInfo, LinkInspectionError> {
        let http = probe.response
        guard (200...299).contains(http.statusCode) else {
            return .failure(.httpStatus(http.statusCode))
        }
        let finalURL = probe.finalURL
        let headers = http.allHeaderFields
        func header(_ name: String) -> String? {
            for (key, value) in headers {
                if let keyString = key as? String, keyString.caseInsensitiveCompare(name) == .orderedSame {
                    return "\(value)"
                }
            }
            return nil
        }

        let rawMime = header("Content-Type")?.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let dispositionName = parseContentDisposition(header("Content-Disposition"))
        let urlName = finalURL.lastPathComponent.removingPercentEncoding ?? finalURL.lastPathComponent
        let pathExt = (urlName as NSString).pathExtension.lowercased()
        let dispositionExt = ((dispositionName ?? "") as NSString).pathExtension.lowercased()

        // Explicitly reject HTML/login pages even if the URL path ends with .mp4.
        if rawMime.hasPrefix("text/") || rawMime.contains("json") || rawMime.contains("html") || rawMime.contains("xml") || rawMime.hasPrefix("image/") {
            return .failure(.notDirectMedia)
        }

        var fileExtension = ""
        if allKnownMediaExtensions.contains(pathExt) {
            fileExtension = pathExt
        } else if allKnownMediaExtensions.contains(dispositionExt) {
            fileExtension = dispositionExt
        } else if let mapped = mimeExtension(for: rawMime), allKnownMediaExtensions.contains(mapped) {
            fileExtension = mapped
        } else if rawMime.hasPrefix("video/") || rawMime.hasPrefix("audio/") {
            return .failure(.notDirectMedia)
        }
        guard allKnownMediaExtensions.contains(fileExtension) else {
            return .failure(.notDirectMedia)
        }

        let supportsRanges = (header("Accept-Ranges")?.lowercased().contains("bytes") ?? false) || http.statusCode == 206

        var totalSize: Int64?
        if let lengthString = header("Content-Length"), let length = Int64(lengthString), length > 0 {
            totalSize = length
        }
        if http.statusCode == 206, let rangeHeader = header("Content-Range"), let totalPart = rangeHeader.components(separatedBy: "/").last?.trimmingCharacters(in: .whitespaces), let total = Int64(totalPart) {
            totalSize = total
        }

        var rawName = dispositionName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if rawName.isEmpty {
            rawName = urlName
        }
        rawName = sanitizeFileName(rawName)
        if rawName.isEmpty { rawName = "Genius Media" }
        if ((rawName as NSString).pathExtension.isEmpty) {
            rawName += "." + fileExtension
        }
        // Ensure the chosen extension matches what we parsed (e.g. URL ends with .php).
        let nameExt = (rawName as NSString).pathExtension.lowercased()
        let baseName: String
        if nameExt == fileExtension {
            baseName = (rawName as NSString).deletingPathExtension
        } else {
            baseName = rawName
            rawName += "." + fileExtension
        }
        let cleanBase = sanitizeFileName(baseName).isEmpty ? "Genius Media" : sanitizeFileName(baseName)

        return .success(LinkInfo(
            originalURL: originalURL,
            finalURL: finalURL,
            suggestedFileName: cleanBase + "." + fileExtension,
            baseName: cleanBase,
            fileExtension: fileExtension,
            mimeType: rawMime.isEmpty ? nil : rawMime,
            fileSize: totalSize,
            supportsRanges: supportsRanges
        ))
    }

    private static func parseContentDisposition(_ value: String?) -> String? {
        guard let value = value, !value.isEmpty else { return nil }
        // RFC 5987 filename*=UTF-8''name.ext has priority.
        if let starRange = value.range(of: "filename*=", options: .caseInsensitive) {
            var rest = String(value[starRange.upperBound...])
            if let semi = rest.firstIndex(of: ";") { rest = String(rest[..<semi]) }
            rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            if let quote = rest.first, quote == "\"" || quote == "'" {
                rest = String(rest.dropFirst())
                if rest.last == quote { rest.removeLast() }
            }
            if let encoded = rest.components(separatedBy: "''").last {
                return encoded.removingPercentEncoding ?? encoded
            }
        }
        if let range = value.range(of: "filename=", options: .caseInsensitive) {
            var rest = String(value[range.upperBound...])
            if let semi = rest.firstIndex(of: ";") { rest = String(rest[..<semi]) }
            rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            if rest.count >= 2, rest.hasPrefix("\""), rest.hasSuffix("\"") {
                rest = String(rest.dropFirst().dropLast())
            }
            return rest
        }
        return nil
    }

    static func sanitizeFileName(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.components(separatedBy: CharacterSet(charactersIn: "/\\:\0\n\r\t")).joined(separator: " ")
        while value.hasPrefix(".") { value.removeFirst() }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count > 120 {
            let ns = value as NSString
            let ext = ns.pathExtension
            let base = ns.deletingPathExtension
            let allowed = max(1, 120 - (ext.isEmpty ? 0 : ext.count + 1))
            value = String(base.prefix(allowed)) + (ext.isEmpty ? "" : "." + ext)
        }
        return value
    }
}

private final class LinkProbeOperation: NSObject, URLSessionDataDelegate {
    private let url: URL
    private let completion: (Result<ProbeResponse, LinkInspectionError>) -> Void
    private var session: URLSession?
    private var isRangeProbe = false
    private var finished = false
    private var capturedRangeResponse: HTTPURLResponse?

    init(url: URL, completion: @escaping (Result<ProbeResponse, LinkInspectionError>) -> Void) {
        self.url = url
        self.completion = completion
    }

    func start() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 14_0 like Mac OS X) AppleWebKit/605.1.15 GeniusMedia/1.0",
            "Accept": "*/*"
        ]
        let newSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        session = newSession
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        newSession.dataTask(with: request).resume()
    }

    func cancel() {
        finish(.failure(.network("cancelled")))
    }

    private func startRangeProbe() {
        isRangeProbe = true
        guard let session = session else {
            finish(.failure(.network("No session")))
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        session.dataTask(with: request).resume()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if isRangeProbe {
            let http = response as? HTTPURLResponse
            capturedRangeResponse = http
            if let http = http, (200...299).contains(http.statusCode) {
                finish(.success(ProbeResponse(response: http, finalURL: http.url ?? url)))
            } else {
                finish(.failure(.httpStatus(http?.statusCode ?? -1)))
            }
            completionHandler(.cancel)
        } else {
            completionHandler(.allow)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !finished else { return }
        if isRangeProbe {
            if let captured = capturedRangeResponse {
                if (200...299).contains(captured.statusCode) {
                    finish(.success(ProbeResponse(response: captured, finalURL: captured.url ?? url)))
                } else {
                    finish(.failure(.httpStatus(captured.statusCode)))
                }
            } else if let error = error {
                finish(.failure(.network(error.localizedDescription)))
            } else {
                finish(.failure(.network("Empty response")))
            }
            return
        }

        if let http = task.response as? HTTPURLResponse {
            if (200...299).contains(http.statusCode) {
                finish(.success(ProbeResponse(response: http, finalURL: http.url ?? url)))
            } else if [400, 403, 405, 501].contains(http.statusCode) {
                startRangeProbe()
            } else {
                finish(.failure(.httpStatus(http.statusCode)))
            }
        } else if let error = error {
            finish(.failure(.network(error.localizedDescription)))
        } else {
            finish(.failure(.network("Empty response")))
        }
    }

    private func finish(_ result: Result<ProbeResponse, LinkInspectionError>) {
        guard !finished else { return }
        finished = true
        session?.invalidateAndCancel()
        session = nil
        let callback = completion
        DispatchQueue.main.async { callback(result) }
    }
}
