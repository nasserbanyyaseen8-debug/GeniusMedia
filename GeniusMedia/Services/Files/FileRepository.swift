import Foundation

struct FileQueryResult {
    let items: [FileItem]
    let folderIsEmpty: Bool
    let isSearchResult: Bool
}

/// Thread-safe-by-convention file operations confined to the app's library folder.
/// Read methods never mutate state, so `LibraryViewModel` can call them off the main thread.
final class FileRepository {
    private let fm = FileManager.default

    var libraryRoot: URL {
        StoragePaths.ensureCoreDirectories()
        return StoragePaths.libraryRoot
    }

    // MARK: - Path validation

    /// Normalizes a relative path and rejects traversal. Empty string maps to root.
    func validatedPath(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return "" }
        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        for part in parts {
            if part.isEmpty || part == "." || part == ".." || part.contains("\\") || part.contains("\0") { return nil }
        }
        return parts.joined(separator: "/")
    }

    func url(forRelativePath path: String) -> URL {
        StoragePaths.url(forRelativePath: path)
    }

    func relativePath(for url: URL) -> String? {
        let rootPath = libraryRoot.standardizedFileURL.path
        let target = url.standardizedFileURL.path
        if target == rootPath { return "" }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard target.hasPrefix(prefix) else { return nil }
        return String(target.dropFirst(prefix.count))
    }

    func exists(atRelativePath path: String) -> Bool {
        fm.fileExists(atPath: url(forRelativePath: path).path)
    }

    // MARK: - Queries

    func item(atRelativePath path: String) throws -> FileItem {
        guard let valid = validatedPath(path) else { throw FileRepositoryError.notFound }
        let target = url(forRelativePath: valid)
        guard fm.fileExists(atPath: target.path) else { throw FileRepositoryError.notFound }
        guard let item = makeItem(at: target, isDirectory: nil) else { throw FileRepositoryError.notFound }
        return item
    }

    func query(folderPath: String, searchText: String, filter: FileFilter, sortField: FileSortField, ascending: Bool) throws -> FileQueryResult {
        let folder = validatedPath(folderPath) ?? ""
        let folderURL = url(forRelativePath: folder)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: folderURL.path, isDirectory: &isDir) else { throw FileRepositoryError.notFound }
        guard isDir.boolValue else { throw FileRepositoryError.notFound }

        let rawChildren = (try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        let folderIsEmpty = rawChildren.isEmpty
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        var results: [FileItem] = []
        if !query.isEmpty {
            // Instant global search across the whole library.
            let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .creationDateKey, .contentModificationDateKey]
            if let enumerator = fm.enumerator(at: libraryRoot, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                for case let fileURL as URL in enumerator {
                    guard let name = relativePath(for: fileURL)?.split(separator: "/").last.map(String.init) else { continue }
                    guard name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "ar_SA")) != nil else { continue }
                    guard let item = makeItem(at: fileURL, isDirectory: nil) else { continue }
                    if let wanted = filter.category {
                        guard !item.isDirectory, item.category == wanted else { continue }
                    }
                    results.append(item)
                }
            }
        } else {
            for child in rawChildren {
                guard let item = makeItem(at: child, isDirectory: nil) else { continue }
                if let wanted = filter.category {
                    guard !item.isDirectory, item.category == wanted else { continue }
                }
                results.append(item)
            }
        }

        results = sort(results, by: sortField, ascending: ascending)
        return FileQueryResult(items: results, folderIsEmpty: folderIsEmpty, isSearchResult: !query.isEmpty)
    }

    func allFolders(excludingPath excluded: String?) -> [FolderDestination] {
        let rootURL = libraryRoot
        var folders: [FolderDestination] = []
        guard let enumerator = fm.enumerator(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return folders
        }
        for case let url as URL in enumerator {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            guard let rel = relativePath(for: url), !rel.isEmpty else { continue }
            if let excluded = excluded, (rel == excluded || rel.hasPrefix(excluded + "/")) {
                enumerator.skipDescendants()
                continue
            }
            let depth = rel.split(separator: "/").count
            folders.append(FolderDestination(relativePath: rel, name: url.lastPathComponent, depth: depth, isRoot: false))
        }
        return folders.sorted { $0.relativePath.localizedCaseInsensitiveCompare($1.relativePath) == .orderedAscending }
    }

    func allFolderPaths() -> [String] {
        allFolders(excludingPath: nil).map { $0.relativePath }
    }

    // MARK: - Mutations

    @discardableResult
    func createFolder(named rawName: String, in parentPath: String) throws -> FileItem {
        let name = try sanitizedName(rawName)
        let parent = validatedPath(parentPath) ?? ""
        let parentURL = url(forRelativePath: parent)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: parentURL.path, isDirectory: &isDir), isDir.boolValue else { throw FileRepositoryError.notFound }
        let destination = parentURL.appendingPathComponent(name, isDirectory: true)
        guard !fm.fileExists(atPath: destination.path) else { throw FileRepositoryError.nameTaken }
        do {
            try fm.createDirectory(at: destination, withIntermediateDirectories: false, attributes: nil)
            guard let item = makeItem(at: destination, isDirectory: true) else { throw FileRepositoryError.io("create folder") }
            return item
        } catch let error as FileRepositoryError {
            throw error
        } catch {
            throw FileRepositoryError.io(error.localizedDescription)
        }
    }

    /// Returns an existing root folder with that name, or creates a uniquely-named one.
    @discardableResult
    func ensureRootFolder(preferredName: String) throws -> FileItem {
        let cleanBase = (try? sanitizedName(preferredName)) ?? "Imports"
        let existing = url(forRelativePath: cleanBase)
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: existing.path, isDirectory: &isDir), isDir.boolValue {
            if let item = makeItem(at: existing, isDirectory: true) { return item }
        }
        var candidate = cleanBase
        var counter = 2
        while fm.fileExists(atPath: url(forRelativePath: candidate).path) {
            candidate = "\(cleanBase) \(counter)"
            counter += 1
        }
        return try createFolder(named: candidate, in: "")
    }

    @discardableResult
    func rename(item: FileItem, to rawName: String) throws -> FileItem {
        guard let sourceRel = validatedPath(item.relativePath), !sourceRel.isEmpty else { throw FileRepositoryError.notFound }
        let sourceURL = url(forRelativePath: sourceRel)
        guard fm.fileExists(atPath: sourceURL.path) else { throw FileRepositoryError.notFound }

        var proposed = try sanitizedName(rawName)
        if !item.isDirectory, !item.fileExtension.isEmpty, !proposed.contains(".") {
            proposed += "." + item.fileExtension
        }
        let parentURL = sourceURL.deletingLastPathComponent()
        let destination = parentURL.appendingPathComponent(proposed, isDirectory: item.isDirectory)

        if sourceURL.lastPathComponent == proposed { return try self.item(atRelativePath: sourceRel) }

        let sameIgnoringCase = sourceURL.path.lowercased() == destination.path.lowercased()
        if fm.fileExists(atPath: destination.path) && !sameIgnoringCase {
            throw FileRepositoryError.nameTaken
        }
        do {
            if sameIgnoringCase && sourceURL.lastPathComponent != proposed {
                let temp = parentURL.appendingPathComponent(".gm-rename-\(UUID().uuidString)", isDirectory: item.isDirectory)
                try fm.moveItem(at: sourceURL, to: temp)
                do {
                    try fm.moveItem(at: temp, to: destination)
                } catch {
                    try? fm.moveItem(at: temp, to: sourceURL)
                    throw error
                }
            } else {
                try fm.moveItem(at: sourceURL, to: destination)
            }
            guard let newRel = relativePath(for: destination) else { throw FileRepositoryError.io("relative path") }
            return try self.item(atRelativePath: newRel)
        } catch let error as FileRepositoryError {
            throw error
        } catch {
            throw FileRepositoryError.io(error.localizedDescription)
        }
    }

    @discardableResult
    func move(item: FileItem, toFolderPath rawDestination: String) throws -> FileItem {
        guard let sourceRel = validatedPath(item.relativePath), !sourceRel.isEmpty else { throw FileRepositoryError.notFound }
        guard let destinationFolder = validatedPath(rawDestination) else { throw FileRepositoryError.notFound }
        let sourceURL = url(forRelativePath: sourceRel)
        guard fm.fileExists(atPath: sourceURL.path) else { throw FileRepositoryError.notFound }

        let destFolderURL = url(forRelativePath: destinationFolder)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: destFolderURL.path, isDirectory: &isDir), isDir.boolValue else { throw FileRepositoryError.notFound }

        if item.parentPath == destinationFolder { throw FileRepositoryError.sameLocation }
        if item.isDirectory, destinationFolder == sourceRel || destinationFolder.hasPrefix(sourceRel + "/") {
            throw FileRepositoryError.cannotMoveIntoSelf
        }
        let destination = destFolderURL.appendingPathComponent(item.name, isDirectory: item.isDirectory)
        guard !fm.fileExists(atPath: destination.path) else { throw FileRepositoryError.nameTaken }
        do {
            try fm.moveItem(at: sourceURL, to: destination)
            guard let newRel = relativePath(for: destination) else { throw FileRepositoryError.io("relative path") }
            return try self.item(atRelativePath: newRel)
        } catch let error as FileRepositoryError {
            throw error
        } catch {
            throw FileRepositoryError.io(error.localizedDescription)
        }
    }

    func delete(item: FileItem) throws {
        guard let rel = validatedPath(item.relativePath), !rel.isEmpty else { throw FileRepositoryError.notFound }
        let target = url(forRelativePath: rel)
        guard fm.fileExists(atPath: target.path) else { throw FileRepositoryError.notFound }
        do {
            try fm.removeItem(at: target)
        } catch {
            throw FileRepositoryError.io(error.localizedDescription)
        }
    }

    /// Moves an external file into the library. Collisions get " 2", " 3"... suffixes.
    @discardableResult
    func importFile(from sourceURL: URL, preferredFileName: String?, toFolderPath rawFolder: String) throws -> FileItem {
        let folder = validatedPath(rawFolder) ?? ""
        let folderURL = url(forRelativePath: folder)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: folderURL.path, isDirectory: &isDir), isDir.boolValue else { throw FileRepositoryError.notFound }

        let rawName = preferredFileName ?? sourceURL.lastPathComponent
        let safe = (try? sanitizedName(rawName)) ?? "File-\(Int(Date().timeIntervalSince1970))"
        let destination = uniqueFileURL(inFolder: folder, fileName: safe)
        do {
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            do {
                try fm.moveItem(at: sourceURL, to: destination)
            } catch {
                try fm.copyItem(at: sourceURL, to: destination)
                try? fm.removeItem(at: sourceURL)
            }
            guard let rel = relativePath(for: destination) else { throw FileRepositoryError.io("relative path") }
            return try item(atRelativePath: rel)
        } catch let error as FileRepositoryError {
            throw error
        } catch {
            throw FileRepositoryError.io(error.localizedDescription)
        }
    }

    /// Chooses a non-existing URL inside the given folder, appending " 2", " 3"...
    func uniqueFileURL(inFolder folderPath: String, fileName: String) -> URL {
        let folderURL = url(forRelativePath: validatedPath(folderPath) ?? "")
        let clean = (try? sanitizedName(fileName)) ?? "file"
        let ns = clean as NSString
        let ext = ns.pathExtension
        let base = ns.deletingPathExtension
        var candidate = folderURL.appendingPathComponent(clean, isDirectory: false)
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            candidate = folderURL.appendingPathComponent(nextName, isDirectory: false)
            counter += 1
        }
        return candidate
    }

    func uniqueFileURLInRoot(preferredFileName: String) -> URL {
        uniqueFileURL(inFolder: "", fileName: preferredFileName)
    }

    // MARK: - Helpers

    private func sanitizedName(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 150 else { throw FileRepositoryError.invalidName }
        if trimmed == "." || trimmed == ".." || trimmed.hasPrefix(".") { throw FileRepositoryError.invalidName }
        let forbidden = CharacterSet(charactersIn: "/\\:\0\n\r\t")
        if trimmed.rangeOfCharacter(from: forbidden) != nil { throw FileRepositoryError.invalidName }
        // Reject Windows-reserved trailing dots/spaces for cross-platform friendliness.
        if trimmed.hasSuffix(".") || trimmed.hasSuffix(" ") { throw FileRepositoryError.invalidName }
        return trimmed
    }

    private func makeItem(at url: URL, isDirectory hinted: Bool?) -> FileItem? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .creationDateKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        let isDir = hinted ?? values.isDirectory ?? false
        guard let rel = relativePath(for: url) else { return nil }
        let name = url.lastPathComponent
        let created = values.creationDate ?? values.contentModificationDate ?? Date()
        let modified = values.contentModificationDate ?? created
        if isDir {
            // Folders report their recursive size so size sorting is meaningful.
            let dirSize = folderSize(url)
            return FileItem(relativePath: rel, name: name, isDirectory: true, size: dirSize, createdAt: created, modifiedAt: modified, category: nil, fileExtension: "")
        }
        let ext = url.pathExtension.lowercased()
        let size = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        return FileItem(relativePath: rel, name: name, isDirectory: false, size: size, createdAt: created, modifiedAt: modified, category: FileCategory.detect(extension: ext), fileExtension: ext)
    }

    private func folderSize(_ url: URL) -> Int64 {
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]), values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    private func sort(_ items: [FileItem], by field: FileSortField, ascending: Bool) -> [FileItem] {
        // Folders always precede files; within each group the chosen field applies.
        func compare(_ a: FileItem, _ b: FileItem) -> Bool {
            let result: ComparisonResult
            switch field {
            case .name:
                result = a.name.localizedCaseInsensitiveCompare(b.name)
            case .date:
                result = a.modifiedAt.compare(b.modifiedAt)
            case .size:
                result = a.size == b.size ? .orderedSame : (a.size < b.size ? .orderedAscending : .orderedDescending)
            case .type:
                let at = a.isDirectory ? "" : (a.category?.rawValue ?? "zzz") + "." + a.fileExtension
                let bt = b.isDirectory ? "" : (b.category?.rawValue ?? "zzz") + "." + b.fileExtension
                result = at.localizedCaseInsensitiveCompare(bt)
            }
            if result == .orderedSame {
                let nameResult = a.name.localizedCaseInsensitiveCompare(b.name)
                if nameResult != .orderedSame {
                    return ascending ? nameResult == .orderedAscending : nameResult == .orderedDescending
                }
                return a.relativePath < b.relativePath
            }
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
        let dirs = items.filter { $0.isDirectory }.sorted(by: compare)
        let files = items.filter { !$0.isDirectory }.sorted(by: compare)
        return dirs + files
    }
}
