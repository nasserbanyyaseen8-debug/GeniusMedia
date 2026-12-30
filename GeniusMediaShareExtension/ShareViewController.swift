import UIKit
import AVFoundation

/// Share Extension for Genius Media.
///
/// Collects shared links (YouTube / Instagram / TikTok / X / direct media URLs)
/// and shared files, photos or videos, stores them inside the App Group inbox
/// (`Inbox/pending.json` + `Inbox/Attachments/…`) and then hands control back
/// to the main app. The main app (`SharedInboxService`) consumes the inbox on
/// `geniusmedia://inbox` or on its next activation.
final class ShareViewController: UIViewController {

    private let appGroupID = "group.com.geniusmedia.app"
    private let maxProviders = 12

    private var links: [String] = []
    private var attachments: [String] = []
    private let workQueue = DispatchQueue(label: "com.geniusmedia.share.work")
    private var didStart = false
    private var isDone = false

    private let backgroundLayer = CAGradientLayer()
    private let iconLayer = CAGradientLayer()
    private let iconContainer = UIView()
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let openButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)
    private let stack = UIStackView()
    private let buttonRow = UIStackView()

    private var isArabic: Bool {
        let value = UserDefaults(suiteName: appGroupID)?.string(forKey: "appLanguage") ?? "ar"
        return value.lowercased() != "en"
    }

    private func text(_ arabic: String, _ english: String) -> String {
        isArabic ? arabic : english
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupBackground()
        setupViews()
        preferredContentSize = CGSize(width: 0, height: 390)
        showWorkingState()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        backgroundLayer.frame = view.bounds
        iconLayer.frame = iconContainer.bounds
        iconLayer.cornerRadius = iconContainer.bounds.width * 0.28
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStart else { return }
        didStart = true
        beginProcessing()
    }

    // MARK: - UI setup

    private func setupBackground() {
        backgroundLayer.colors = [
            UIColor(red: 0.035, green: 0.031, blue: 0.078, alpha: 1).cgColor,
            UIColor(red: 0.078, green: 0.063, blue: 0.180, alpha: 1).cgColor
        ]
        backgroundLayer.startPoint = CGPoint(x: 0, y: 0)
        backgroundLayer.endPoint = CGPoint(x: 1, y: 1)
        view.layer.insertSublayer(backgroundLayer, at: 0)
    }

    private func setupViews() {
        // Icon
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.layer.cornerRadius = 18
        iconContainer.layer.masksToBounds = true
        iconLayer.colors = [
            UIColor(red: 0.545, green: 0.361, blue: 0.965, alpha: 1).cgColor,
            UIColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1).cgColor
        ]
        iconLayer.startPoint = CGPoint(x: 0, y: 0)
        iconLayer.endPoint = CGPoint(x: 1, y: 1)
        iconContainer.layer.insertSublayer(iconLayer, at: 0)
        iconContainer.addSubview(iconImageView)

        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.image = UIImage(systemName: "play.fill")
        iconImageView.tintColor = .white
        iconImageView.contentMode = .scaleAspectFit
        NSLayoutConstraint.activate([
            iconContainer.widthAnchor.constraint(equalToConstant: 64),
            iconContainer.heightAnchor.constraint(equalToConstant: 64),
            iconImageView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor, constant: 2),
            iconImageView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 28),
            iconImageView.heightAnchor.constraint(equalToConstant: 28)
        ])

        // Title
        titleLabel.text = "Genius Media"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 25, weight: .heavy)
        titleLabel.textAlignment = .center

        let subTitleLabel = UILabel()
        subTitleLabel.text = "جينيوس ميديا"
        subTitleLabel.textColor = UIColor(red: 0.220, green: 0.741, blue: 0.973, alpha: 1)
        subTitleLabel.font = .systemFont(ofSize: 13, weight: .bold)
        subTitleLabel.textAlignment = .center

        // Status
        statusLabel.textColor = UIColor(white: 0.82, alpha: 1)
        statusLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        spinner.color = UIColor(red: 0.545, green: 0.361, blue: 0.965, alpha: 1)
        spinner.hidesWhenStopped = true
        spinner.transform = CGAffineTransform(scaleX: 1.15, y: 1.15)

        // Buttons
        openButton.setTitle(text("افتح Genius Media", "Open Genius Media"), for: .normal)
        openButton.setTitleColor(.white, for: .normal)
        openButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        openButton.backgroundColor = UIColor(red: 0.545, green: 0.361, blue: 0.965, alpha: 1)
        openButton.layer.cornerRadius = 16
        openButton.layer.shadowColor = UIColor(red: 0.545, green: 0.361, blue: 0.965, alpha: 1).cgColor
        openButton.layer.shadowOpacity = 0.45
        openButton.layer.shadowRadius = 14
        openButton.layer.shadowOffset = CGSize(width: 0, height: 7)
        openButton.heightAnchor.constraint(equalToConstant: 52).isActive = true
        openButton.addTarget(self, action: #selector(openTapped), for: .touchUpInside)

        closeButton.setTitle(text("إلغاء", "Cancel"), for: .normal)
        closeButton.setTitleColor(UIColor(white: 0.72, alpha: 1), for: .normal)
        closeButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        buttonRow.axis = .vertical
        buttonRow.spacing = 8
        buttonRow.alignment = .fill
        buttonRow.addArrangedSubview(openButton)
        buttonRow.addArrangedSubview(closeButton)

        // Vertical stack
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconContainer)
        stack.setCustomSpacing(14, after: iconContainer)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(subTitleLabel)
        stack.setCustomSpacing(16, after: subTitleLabel)
        stack.addArrangedSubview(spinner)
        stack.addArrangedSubview(statusLabel)
        stack.setCustomSpacing(20, after: statusLabel)

        let buttonContainer = UIStackView(arrangedSubviews: [buttonRow])
        buttonContainer.axis = .vertical
        stack.addArrangedSubview(buttonContainer)

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -6),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -26),
            buttonContainer.widthAnchor.constraint(equalTo: stack.widthAnchor),
            statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    private func showWorkingState() {
        spinner.startAnimating()
        openButton.isHidden = true
        closeButton.setTitle(text("إلغاء", "Cancel"), for: .normal)
        statusLabel.text = text("نجهّز المشاركة…", "Preparing your share…")
    }

    private func showSuccess(message: String) {
        spinner.stopAnimating()
        openButton.isHidden = false
        closeButton.setTitle(text("تم", "Done"), for: .normal)
        statusLabel.textColor = UIColor(white: 0.9, alpha: 1)
        statusLabel.text = message
    }

    private func showFailure(message: String) {
        spinner.stopAnimating()
        openButton.isHidden = true
        closeButton.setTitle(text("إغلاق", "Close"), for: .normal)
        statusLabel.textColor = UIColor(red: 1.0, green: 0.55, blue: 0.60, alpha: 1)
        statusLabel.text = message
    }

    // MARK: - Processing

    private func beginProcessing() {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty else {
            finishBatch()
            return
        }
        let group = DispatchGroup()
        for provider in providers.prefix(maxProviders) {
            group.enter()
            handle(provider: provider) {
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.finishBatch()
        }
    }

    /// Loads one item provider, stores it, and calls `completion` exactly once.
    private func handle(provider: NSItemProvider, completion: @escaping () -> Void) {
        let once = OnceFlag()
        let finish: () -> Void = {
            once.run { completion() }
        }
        let candidates = [
            "public.file-url", "public.url", "public.image", "public.movie",
            "public.plain-text", "public.text", "public.data", "public.item"
        ]
        guard let typeID = candidates.first(where: { provider.hasItemConformingToTypeIdentifier($0) }) else {
            finish()
            return
        }
        let suggested = provider.suggestedName
        provider.loadItem(forTypeIdentifier: typeID, options: nil) { [weak self] item, _ in
            guard let self = self else {
                finish()
                return
            }
            self.workQueue.async {
                self.store(item: item, typeID: typeID, suggestedName: suggested)
                finish()
            }
        }
    }

    /// Runs on `workQueue`.
    private func store(item: NSSecureCoding?, typeID: String, suggestedName: String?) {
        if let url = item as? URL {
            store(url: url, suggestedName: suggestedName)
            return
        }
        if let nsURL = item as? NSURL, let url = nsURL as? URL {
            store(url: url, suggestedName: suggestedName)
            return
        }
        if let asset = item as? AVURLAsset {
            copyFile(from: asset.url, preferredName: suggestedName ?? asset.url.lastPathComponent)
            return
        }
        if let image = item as? UIImage {
            storeImage(image)
            return
        }
        if let data = item as? Data {
            storeData(data, typeID: typeID, suggestedName: suggestedName)
            return
        }
        if let string = item as? String {
            appendLinks(from: string)
            return
        }
        if let attributed = item as? NSAttributedString {
            appendLinks(from: attributed.string)
            return
        }
    }

    private func store(url: URL, suggestedName: String?) {
        if url.isFileURL {
            copyFile(from: url, preferredName: suggestedName ?? url.lastPathComponent)
        } else if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
            appendLink(url.absoluteString)
        }
    }

    private func appendLinks(from text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
           url.host != nil {
            appendLink(url.absoluteString)
            return
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        for match in detector.matches(in: trimmed, options: [], range: range) {
            if let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                appendLink(url.absoluteString)
            }
        }
    }

    private func appendLink(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, links.count < 20, !links.contains(value) else { return }
        links.append(value)
    }

    private func appendAttachment(_ name: String) {
        guard !attachments.contains(name) else { return }
        attachments.append(name)
    }

    // MARK: - File storage (App Group inbox)

    private func inboxDirectories() -> (inbox: URL, attachments: URL)? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        let inbox = container.appendingPathComponent("Inbox", isDirectory: true)
        let attachmentsDir = inbox.appendingPathComponent("Attachments", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: attachmentsDir, withIntermediateDirectories: true, attributes: nil)
            return (inbox, attachmentsDir)
        } catch {
            return nil
        }
    }

    private func copyFile(from source: URL, preferredName: String?) {
        guard let dirs = inboxDirectories() else { return }
        let fm = FileManager.default
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }
        guard fm.fileExists(atPath: source.path) else { return }

        var name = sanitizeFileName(preferredName ?? source.lastPathComponent)
        if name.isEmpty { name = "File-\(timestamp()).\(source.pathExtension.isEmpty ? "dat" : source.pathExtension)" }
        let finalName = uniqueName(in: dirs.attachments, name: name)
        let destination = dirs.attachments.appendingPathComponent(finalName)
        do {
            try fm.copyItem(at: source, to: destination)
            appendAttachment(finalName)
        } catch {
            // Some providers hand out temporary URLs that must be moved, not copied.
            do {
                try fm.moveItem(at: source, to: destination)
                appendAttachment(finalName)
            } catch {
                return
            }
        }
    }

    private func storeImage(_ image: UIImage) {
        guard let dirs = inboxDirectories() else { return }
        guard let data = image.jpegData(compressionQuality: 0.92) else { return }
        let name = uniqueName(in: dirs.attachments, name: "Image-\(timestamp()).jpg")
        let destination = dirs.attachments.appendingPathComponent(name)
        do {
            try data.write(to: destination, options: .atomic)
            appendAttachment(name)
        } catch {
            return
        }
    }

    private func storeData(_ data: Data, typeID: String, suggestedName: String?) {
        guard let dirs = inboxDirectories(), !data.isEmpty else { return }
        if typeID == "public.image", let image = UIImage(data: data) {
            storeImage(image)
            return
        }
        var ext = "dat"
        if typeID == "public.image" { ext = "jpg" }
        else if typeID == "public.movie" { ext = "mp4" }
        else if let suggested = suggestedName {
            let suggestedExt = (suggested as NSString).pathExtension.lowercased()
            if !suggestedExt.isEmpty { ext = suggestedExt }
        }
        var base = sanitizeFileName(suggestedName?.isEmpty == false ? suggestedName! : "File-\(timestamp())")
        if base.isEmpty { base = "File-\(timestamp())" }
        if (base as NSString).pathExtension.isEmpty { base += "." + ext }
        let name = uniqueName(in: dirs.attachments, name: base)
        let destination = dirs.attachments.appendingPathComponent(name)
        do {
            try data.write(to: destination, options: .atomic)
            appendAttachment(name)
        } catch {
            return
        }
    }

    private func sanitizeFileName(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|\0\n\r\t")
        value = value.components(separatedBy: forbidden).joined(separator: " ")
        while value.hasPrefix(".") { value.removeFirst() }
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count > 110 {
            let ns = value as NSString
            let ext = ns.pathExtension
            let base = ns.deletingPathExtension
            let limit = max(1, 110 - (ext.isEmpty ? 0 : ext.count + 1))
            value = String(base.prefix(limit)) + (ext.isEmpty ? "" : "." + ext)
        }
        return value
    }

    private func uniqueName(in directory: URL, name: String) -> String {
        let fm = FileManager.default
        var candidate = name
        let ns = name as NSString
        let ext = ns.pathExtension
        let base = ns.deletingPathExtension
        var counter = 2
        while fm.fileExists(atPath: directory.appendingPathComponent(candidate).path) {
            candidate = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            counter += 1
        }
        return candidate
    }

    private func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    // MARK: - Finalize inbox batch

    private struct PendingBatch: Codable {
        var links: [String]
        var attachments: [String]
    }

    private func finishBatch() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let merged = self.mergedBatch()
            let wrote = self.writePending(merged)
            DispatchQueue.main.async {
                if merged.links.isEmpty && merged.attachments.isEmpty {
                    self.showFailure(message: self.text(
                        "ما لقينا رابط أو ملف نقدر نشاركه.",
                        "Nothing shareable was found in this share."
                    ))
                } else if !wrote {
                    self.showFailure(message: self.text(
                        "تعذر تجهيز المحتوى. جرب مرة ثانية.",
                        "Couldn't prepare the shared content. Please try again."
                    ))
                } else {
                    self.isDone = true
                    self.showSuccess(message: self.successMessage(for: merged))
                    self.autoOpenHostApp()
                }
            }
        }
    }

    private func successMessage(for batch: PendingBatch) -> String {
        var parts: [String] = []
        if !batch.links.isEmpty {
            parts.append(text("\(batch.links.count) رابط", batch.links.count == 1 ? "1 link" : "\(batch.links.count) links"))
        }
        if !batch.attachments.isEmpty {
            parts.append(text("\(batch.attachments.count) ملف", batch.attachments.count == 1 ? "1 file" : "\(batch.attachments.count) files"))
        }
        let summary = parts.joined(separator: text(" و ", " & "))
        return text(
            "جاهز ✅ استلمنا \(summary).\nافتح Genius Media لإكمال التحميل.",
            "Ready ✅ Received \(summary).\nOpen Genius Media to continue."
        )
    }

    /// Runs on `workQueue`. Merges with an existing pending batch so nothing is lost.
    private func mergedBatch() -> PendingBatch {
        var merged = PendingBatch(links: [], attachments: [])
        if let inbox = inboxDirectories()?.inbox {
            let pendingURL = inbox.appendingPathComponent("pending.json")
            if let data = try? Data(contentsOf: pendingURL),
               let existing = try? JSONDecoder().decode(PendingBatch.self, from: data) {
                merged = existing
            }
        }
        for link in links where !merged.links.contains(link) {
            merged.links.append(link)
        }
        for attachment in attachments where !merged.attachments.contains(attachment) {
            merged.attachments.append(attachment)
        }
        return merged
    }

    /// Runs on `workQueue`.
    private func writePending(_ batch: PendingBatch) -> Bool {
        guard let inbox = inboxDirectories()?.inbox else { return false }
        let pendingURL = inbox.appendingPathComponent("pending.json")
        guard let data = try? JSONEncoder().encode(batch) else { return false }
        do {
            try data.write(to: pendingURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Opening the host app

    private func hostURL() -> URL? {
        URL(string: "geniusmedia://inbox")
    }

    /// Best-effort auto-open right after a successful save (iOS may decline in share extensions).
    private func autoOpenHostApp() {
        guard let url = hostURL() else { return }
        extensionContext?.open(url) { [weak self] success in
            if success {
                DispatchQueue.main.async { self?.complete() }
            }
        }
    }

    @objc private func openTapped() {
        guard let url = hostURL() else {
            complete()
            return
        }
        extensionContext?.open(url) { [weak self] _ in
            // Whether or not the URL scheme opened, the inbox is already saved;
            // closing the sheet lets the user see the app processing it.
            DispatchQueue.main.async { self?.complete() }
        }
    }

    @objc private func closeTapped() {
        complete()
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

/// Thread-safe one-shot latch so each item provider finishes exactly once.
private final class OnceFlag {
    private var done = false
    private let lock = NSLock()

    func run(_ block: () -> Void) {
        lock.lock()
        if done {
            lock.unlock()
            return
        }
        done = true
        lock.unlock()
        block()
    }
}
