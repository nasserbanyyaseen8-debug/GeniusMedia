import Foundation
import Combine

struct TextInputRequest: Identifiable, Equatable {
    enum Purpose: Equatable {
        case newFolder
        case rename(FileItem)
    }
    let id = UUID()
    let title: String
    let placeholder: String
    let initialText: String
    let confirmTitle: String
    let purpose: Purpose
}

enum FileSheet: Identifiable {
    case preview(FileItem)
    case share(URL)
    case export(URL)
    case move(FileItem)
    case textInput(TextInputRequest)

    var id: String {
        switch self {
        case .preview(let item): return "preview-" + item.id
        case .share(let url): return "share-" + url.path
        case .export(let url): return "export-" + url.path
        case .move(let item): return "move-" + item.id
        case .textInput(let request): return "input-" + request.id.uuidString
        }
    }
}

enum LibraryAlert: Identifiable {
    case delete(FileItem)
    case message(String)

    var id: String {
        switch self {
        case .delete(let item): return "delete-" + item.id
        case .message(let text): return "message-" + text
        }
    }
}

final class LibraryViewModel: ObservableObject {
    let store: FileStore
    let settings: AppSettings
    private let repository: FileRepository

    @Published var folderStack: [FolderDestination]
    @Published var searchText: String = ""
    @Published var filter: FileFilter = .all
    @Published var sortField: FileSortField = .name
    @Published var ascending: Bool = true
    @Published private(set) var state: LibraryState = .loading
    @Published private(set) var isReloading: Bool = false

    @Published var activeSheet: FileSheet?
    @Published var activeAlert: LibraryAlert?
    @Published var toast: ToastMessage?
    @Published private(set) var moveDestinations: [FolderDestination] = []

    private var cancellables = Set<AnyCancellable>()
    private var loadGeneration = 0
    private var toastWork: DispatchWorkItem?
    private var didInitialLoad = false
    private var lastQueryKey = ""

    init(store: FileStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        self.repository = store.repository
        self.folderStack = [FolderDestination(relativePath: "", name: settings.strings.rootFolderName, depth: 0, isRoot: true)]

        $searchText
            .dropFirst()
            .debounce(for: .milliseconds(260), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] _ in self?.reload(showLoading: false) }
            .store(in: &cancellables)

        $filter
            .dropFirst()
            .removeDuplicates()
            .receive(on: RunLoop.main) // @Published emits before the new value is stored
            .sink { [weak self] _ in self?.reload(showLoading: false) }
            .store(in: &cancellables)

        Publishers.CombineLatest($sortField, $ascending)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.reload(showLoading: false) }
            .store(in: &cancellables)

        store.$revision
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.reload(showLoading: false) }
            .store(in: &cancellables)

        reload(showLoading: true)
    }

    // MARK: - Derived values

    var strings: L10n { settings.strings }
    var currentPath: String { folderStack.last?.relativePath ?? "" }
    var isRoot: Bool { currentPath.isEmpty }
    var canGoBack: Bool { folderStack.count > 1 }

    var currentTitle: String {
        guard let last = folderStack.last else { return strings.rootFolderName }
        return last.isRoot ? strings.rootFolderName : last.name
    }

    var subtitle: String {
        if let last = folderStack.last, !last.isRoot {
            return last.relativePath
        }
        return strings.filesSubtitle
    }

    var items: [FileItem] {
        if case .loaded(let items) = state.content { return items }
        return []
    }

    var isSearchActive: Bool { !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func filterTitle(_ filter: FileFilter) -> String {
        switch filter {
        case .all: return strings.all
        case .video: return strings.filterVideos
        case .audio: return strings.filterAudio
        case .image: return strings.filterImages
        case .archive: return strings.filterArchives
        }
    }

    func sortTitle(_ field: FileSortField) -> String {
        switch field {
        case .name: return strings.sortName
        case .date: return strings.sortDate
        case .size: return strings.sortSize
        case .type: return strings.sortType
        }
    }

    func kindLabel(for item: FileItem) -> String {
        if item.isDirectory { return strings.folderLabel }
        switch item.category ?? .other {
        case .video: return strings.kindVideo
        case .audio: return strings.kindAudio
        case .image: return strings.kindImage
        case .archive: return strings.kindArchive
        case .document: return strings.kindDocument
        case .other: return strings.kindOther
        }
    }

    func icon(for item: FileItem) -> String {
        if item.isDirectory { return "folder.fill" }
        switch item.category ?? .other {
        case .video: return "film.fill"
        case .audio: return "music.note"
        case .image: return "photo.fill"
        case .archive: return "archivebox.fill"
        case .document: return "doc.text.fill"
        case .other: return "doc.fill"
        }
    }

    func locationText(for item: FileItem) -> String? {
        guard isSearchActive || filter != .all else { return nil }
        let parent = item.parentPath
        if parent.isEmpty { return strings.rootFolderName }
        return parent.components(separatedBy: "/").joined(separator: " › ")
    }

    func fileURL(for item: FileItem) -> URL {
        repository.url(forRelativePath: item.relativePath)
    }

    // MARK: - Loading

    func reload(showLoading: Bool) {
        if showLoading {
            state = .loading
            isReloading = true
        }
        loadGeneration += 1
        let generation = loadGeneration
        let folderPath = currentPath
        let query = searchText
        let filter = self.filter
        let sortField = self.sortField
        let ascending = self.ascending

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let result = Result { try self.repository.query(folderPath: folderPath, searchText: query, filter: filter, sortField: sortField, ascending: ascending) }
            DispatchQueue.main.async {
                guard generation == self.loadGeneration else { return }
                self.isReloading = false
                switch result {
                case .success(let response):
                    let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    if response.items.isEmpty {
                        if response.isSearchResult {
                            self.state = LibraryState(content: .loaded([]), isSearchResult: true, isFilteredEmpty: true)
                        } else if response.folderIsEmpty {
                            self.state = LibraryState(content: .empty, isSearchResult: false, isFilteredEmpty: false)
                        } else {
                            self.state = LibraryState(content: .loaded([]), isSearchResult: false, isFilteredEmpty: true)
                        }
                    } else {
                        self.state = LibraryState(content: .loaded(response.items), isSearchResult: response.isSearchResult, isFilteredEmpty: false)
                    }
                    _ = trimmedQuery
                case .failure(let error):
                    if let repoError = error as? FileRepositoryError, case .notFound = repoError, !folderPath.isEmpty {
                        // Current folder disappeared; bounce back to root.
                        self.folderStack = [FolderDestination(relativePath: "", name: self.settings.strings.rootFolderName, depth: 0, isRoot: true)]
                        self.reload(showLoading: true)
                    } else {
                        self.state = LibraryState(content: .error(self.message(for: error)), isSearchResult: false, isFilteredEmpty: false)
                    }
                }
            }
        }
        didInitialLoad = true
    }

    // MARK: - Navigation

    func enterFolder(_ item: FileItem) {
        guard item.isDirectory else {
            activeSheet = .preview(item)
            return
        }
        Haptics.selection()
        folderStack.append(FolderDestination(relativePath: item.relativePath, name: item.name, depth: folderStack.count, isRoot: false))
        searchText = ""
        filter = .all
        reload(showLoading: true)
    }

    func goBack() {
        guard canGoBack else { return }
        Haptics.impact(.light)
        folderStack.removeLast()
        searchText = ""
        reload(showLoading: true)
    }

    func goToRoot() {
        guard canGoBack else { return }
        Haptics.impact(.light)
        folderStack = [FolderDestination(relativePath: "", name: strings.rootFolderName, depth: 0, isRoot: true)]
        searchText = ""
        reload(showLoading: true)
    }

    // MARK: - User actions

    func requestNewFolder() {
        let s = strings
        activeSheet = .textInput(TextInputRequest(title: s.newFolder, placeholder: s.folderNamePlaceholder, initialText: "", confirmTitle: s.create, purpose: .newFolder))
    }

    func requestRename(_ item: FileItem) {
        let s = strings
        activeSheet = .textInput(TextInputRequest(title: s.renameTitle, placeholder: s.renamePlaceholder, initialText: item.name, confirmTitle: s.save, purpose: .rename(item)))
    }

    func submitTextInput(_ text: String) {
        guard case .textInput(let request)? = activeSheet else { return }
        activeSheet = nil
        switch request.purpose {
        case .newFolder:
            do {
                _ = try repository.createFolder(named: text, in: currentPath)
                store.markChanged()
                showToast(strings.folderCreated, style: .success)
                Haptics.notify(.success)
            } catch let error as FileRepositoryError {
                activeAlert = .message(message(for: error))
                Haptics.notify(.error)
            } catch {
                activeAlert = .message(strings.errorTitle)
            }
        case .rename(let item):
            do {
                _ = try repository.rename(item: item, to: text)
                store.markChanged()
                showToast(strings.renamedSuccess, style: .success)
                Haptics.notify(.success)
            } catch let error as FileRepositoryError {
                activeAlert = .message(message(for: error))
                Haptics.notify(.error)
            } catch {
                activeAlert = .message(strings.errorTitle)
            }
        }
    }

    func requestDelete(_ item: FileItem) {
        activeAlert = .delete(item)
    }

    func confirmDelete(_ item: FileItem) {
        do {
            try repository.delete(item: item)
            store.markChanged()
            showToast(strings.deletedSuccess, style: .success)
            Haptics.notify(.success)
        } catch let error as FileRepositoryError {
            activeAlert = .message(message(for: error))
            Haptics.notify(.error)
        } catch {
            activeAlert = .message(strings.errorTitle)
        }
    }

    func requestMove(_ item: FileItem) {
        var destinations: [FolderDestination] = [FolderDestination(relativePath: "", name: strings.rootFolderName, depth: 0, isRoot: true)]
        let excluded: String? = item.isDirectory ? item.relativePath : nil
        destinations.append(contentsOf: repository.allFolders(excludingPath: excluded))
        moveDestinations = destinations
        activeSheet = .move(item)
    }

    func move(_ item: FileItem, to destination: FolderDestination) {
        activeSheet = nil
        do {
            _ = try repository.move(item: item, toFolderPath: destination.relativePath)
            store.markChanged()
            showToast(strings.movedSuccess, style: .success)
            Haptics.notify(.success)
        } catch let error as FileRepositoryError {
            activeAlert = .message(message(for: error))
            Haptics.notify(.error)
        } catch {
            activeAlert = .message(strings.errorTitle)
        }
    }

    func openShare(_ item: FileItem) {
        activeSheet = .share(fileURL(for: item))
    }

    func openExport(_ item: FileItem) {
        activeSheet = .export(fileURL(for: item))
    }

    func openPreview(_ item: FileItem) {
        activeSheet = .preview(item)
    }

    func saveToPhotos(_ item: FileItem) {
        guard !item.isDirectory else { return }
        let url = fileURL(for: item)
        PhotoSaver.saveToPhotos(url: url) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success:
                self.showToast(self.strings.savedToPhotos, style: .success)
                Haptics.notify(.success)
            case .failure(.unsupported):
                self.activeAlert = .message(self.strings.saveToPhotosUnsupported)
            case .failure(.denied):
                self.activeAlert = .message(self.strings.photoAccessDenied)
            case .failure(.failed):
                self.activeAlert = .message(self.strings.savePhotoFailed)
            }
        }
    }

    func dismissSheet() {
        activeSheet = nil
    }

    func showToast(_ text: String, style: ToastMessage.Style) {
        toastWork?.cancel()
        let message = ToastMessage(text: text, style: style)
        toast = message
        let work = DispatchWorkItem { [weak self] in
            if self?.toast?.id == message.id { self?.toast = nil }
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }

    private func message(for error: Error) -> String {
        let s = strings
        if let repoError = error as? FileRepositoryError {
            switch repoError {
            case .invalidName: return s.invalidName
            case .nameTaken: return s.nameTaken
            case .notFound: return s.itemNotFound
            case .cannotMoveIntoSelf: return s.cannotMoveIntoSelf
            case .sameLocation: return s.alreadyInThisFolder
            case .io: return s.errorTitle
            }
        }
        return s.errorTitle
    }
}
