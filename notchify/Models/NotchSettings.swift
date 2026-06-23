import AppKit
import Combine
import Foundation

/// Single source of truth for user-configurable preferences.
/// Persisted to UserDefaults so changes survive restarts.
final class NotchSettings: ObservableObject {
    static let shared = NotchSettings()

    // MARK: Behaviour

    @Published var expandOnHover: Bool {
        didSet { defaults.set(expandOnHover, forKey: Keys.expandOnHover) }
    }
    @Published var collapseDelay: Double {
        didSet { defaults.set(collapseDelay, forKey: Keys.collapseDelay) }
    }
    @Published var isPinned: Bool {
        didSet { defaults.set(isPinned, forKey: Keys.isPinned) }
    }

    // MARK: Panes (on = shown as a tab in the panel)

    @Published var showFileShelf: Bool {
        didSet { defaults.set(showFileShelf, forKey: Keys.showFileShelf) }
    }
    @Published var showClipboard: Bool {
        didSet { defaults.set(showClipboard, forKey: Keys.showClipboard) }
    }
    @Published var showTools: Bool {
        didSet { defaults.set(showTools, forKey: Keys.showTools) }
    }
    @Published var showCameraMirror: Bool {
        didSet { defaults.set(showCameraMirror, forKey: Keys.showCameraMirror) }
    }

    // MARK: Runtime geometry (not persisted)

    /// Width of the physical camera notch on the active screen.
    @Published var notchGapWidth: CGFloat = 162
    /// Height of the notch / menu-bar band, so the panel sits just below it.
    @Published var notchBandHeight: CGFloat = 32

    private let defaults: UserDefaults

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        expandOnHover = defaults.object(forKey: Keys.expandOnHover) as? Bool ?? true
        collapseDelay = defaults.object(forKey: Keys.collapseDelay) as? Double ?? 0.35
        isPinned = defaults.object(forKey: Keys.isPinned) as? Bool ?? false
        // Shelf, Clipboard, and Tools on by default; Camera is opt-in so the app
        // never requests camera access until you open that tab.
        showFileShelf = defaults.object(forKey: Keys.showFileShelf) as? Bool ?? true
        showClipboard = defaults.object(forKey: Keys.showClipboard) as? Bool ?? true
        showTools = defaults.object(forKey: Keys.showTools) as? Bool ?? true
        showCameraMirror = defaults.object(forKey: Keys.showCameraMirror) as? Bool ?? false
    }
}

private enum Keys {
    static let expandOnHover = "expandOnHover"
    static let collapseDelay = "collapseDelay"
    static let isPinned = "isPinned"
    static let showFileShelf = "showFileShelf"
    static let showClipboard = "showClipboard"
    static let showTools = "showTools"
    static let showCameraMirror = "showCameraMirror"
}
