import AppKit
import Combine
import Foundation

/// Polls `NSPasteboard.changeCount` every second and maintains a de-duplicated
/// list of recently copied strings. The cap is configurable
/// (`NotchSettings.clipboardLimit`, 0 = unlimited) and, when the user opts in,
/// the history is persisted to disk and restored on launch.
final class ClipboardMonitor: ObservableObject {
    static let shared = ClipboardMonitor()

    @Published private(set) var history: [String] = []
    private var lastChangeCount: Int
    private let settings = NotchSettings.shared
    private var cancellables = Set<AnyCancellable>()

    private init() {
        lastChangeCount = NSPasteboard.general.changeCount

        // Restore a persisted history first, if the user has opted in.
        if settings.persistClipboard {
            history = Self.loadPersisted()
        }

        // Seed with whatever is already on the clipboard so the list isn't empty on
        // first open (the change-count poll only catches copies made while running).
        if let current = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !current.isEmpty {
            history.removeAll { $0 == current }
            history.insert(current, at: 0)
        }
        trim()

        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        // Let macOS coalesce these wakeups with other timers to save energy;
        // clipboard history tolerates a little jitter.
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)

        // React to preference changes: re-trim when the limit drops, and start or
        // stop on-disk persistence as the toggle flips.
        settings.$clipboardLimit
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.trim() }
            .store(in: &cancellables)

        settings.$persistClipboard
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] on in
                guard let self else { return }
                if on { self.persist() } else { Self.deletePersisted() }
            }
            .store(in: &cancellables)

        poll()
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard let str = pb.string(forType: .string) else { return }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        history.removeAll { $0 == trimmed }
        history.insert(trimmed, at: 0)
        trim()
        if settings.persistClipboard { persist() }
    }

    /// Enforce the configured cap (0 = unlimited).
    private func trim() {
        let limit = settings.clipboardLimit
        guard limit > 0, history.count > limit else { return }
        history = Array(history.prefix(limit))
    }

    /// Clear the in-memory history and any on-disk copy.
    func clearAll() {
        history = []
        Self.deletePersisted()
    }

    // MARK: - Persistence

    private static var storeURL: URL? {
        guard let dir = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true)
        else { return nil }
        let appDir = dir.appendingPathComponent("notchify", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        return appDir.appendingPathComponent("clipboard-history.json")
    }

    private func persist() {
        guard let url = Self.storeURL,
              let data = try? JSONEncoder().encode(history) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func loadPersisted() -> [String] {
        guard let url = storeURL,
              let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return items
    }

    private static func deletePersisted() {
        guard let url = storeURL else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
