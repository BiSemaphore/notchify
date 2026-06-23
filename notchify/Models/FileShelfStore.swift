import AppKit
import Combine
import Foundation

struct ShelfEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let path: String
    let createdAt: Date

    var fileName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

final class FileShelfStore: ObservableObject {
    static let shared = FileShelfStore()

    @Published private(set) var entries: [ShelfEntry]

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "nookflow.fileShelf.entries") {
        self.defaults = defaults
        self.key = key
        self.entries = Self.loadEntries(defaults: defaults, key: key)
    }

    // The type is @MainActor (main-actor-by-default), but deinit touches no isolated
    // state. Keep it nonisolated so deallocation doesn't hop to the main executor —
    // the back-deployed main-actor deinit shim (deployment target 14.0) crashes on
    // that hop. See notchifyTests.
    nonisolated deinit {}

    func addFile(at url: URL) {
        guard url.isFileURL else { return }
        let path = url.standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: path) else { return }

        entries.removeAll { $0.path == path }
        entries.insert(ShelfEntry(id: UUID(), path: path, createdAt: .now), at: 0)
        if entries.count > 30 {
            entries = Array(entries.prefix(30))
        }
        persist()
    }

    func remove(id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    func clearAll() {
        entries.removeAll()
        persist()
    }

    func clearMissingFiles() {
        entries.removeAll { !FileManager.default.fileExists(atPath: $0.path) }
        persist()
    }

    func revealInFinder(_ entry: ShelfEntry) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.path)])
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        defaults.set(data, forKey: key)
    }

    private static func loadEntries(defaults: UserDefaults, key: String) -> [ShelfEntry] {
        guard let data = defaults.data(forKey: key),
              let items = try? JSONDecoder().decode([ShelfEntry].self, from: data)
        else {
            return []
        }
        return items.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}
