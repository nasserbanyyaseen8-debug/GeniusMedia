import Foundation
import Combine

/// Shared observable facade over `FileRepository`. Any mutation bumps `revision`,
/// which automatically refreshes every file browser screen.
final class FileStore: ObservableObject {
    let repository: FileRepository
    @Published private(set) var revision: Int = 0

    init(repository: FileRepository = FileRepository()) {
        self.repository = repository
    }

    func markChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.revision &+= 1
        }
    }
}
