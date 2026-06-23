import AppKit
import Combine
import Foundation

/// Polls `NSPasteboard.changeCount` every 0.5 s and maintains a de-duplicated
/// ring-buffer of the last 10 copied strings.
final class ClipboardMonitor: ObservableObject {
    static let shared = ClipboardMonitor()

    @Published private(set) var history: [String] = []
    private var lastChangeCount: Int

    private init() {
        lastChangeCount = NSPasteboard.general.changeCount
        // Seed with whatever is already on the clipboard so the list isn't empty on
        // first open (the change-count poll only catches copies made while running).
        if let current = NSPasteboard.general.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !current.isEmpty {
            history = [current]
        }
        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        // Let macOS coalesce these wakeups with other timers to save energy;
        // clipboard history tolerates a little jitter.
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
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
        if history.count > 10 { history = Array(history.prefix(10)) }
    }
}
