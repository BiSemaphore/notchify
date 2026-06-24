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
    @Published var showFormatter: Bool {
        didSet { defaults.set(showFormatter, forKey: Keys.showFormatter) }
    }

    // MARK: Clipboard

    /// Maximum number of items kept in clipboard history. 0 means unlimited.
    @Published var clipboardLimit: Int {
        didSet { defaults.set(clipboardLimit, forKey: Keys.clipboardLimit) }
    }
    /// When on, clipboard history is written to disk and restored on launch.
    /// Off by default so copied secrets never silently land on disk.
    @Published var persistClipboard: Bool {
        didSet { defaults.set(persistClipboard, forKey: Keys.persistClipboard) }
    }

    // MARK: Hotkey

    /// Master switch for the global show/hide hotkey.
    @Published var hotkeyEnabled: Bool {
        didSet { defaults.set(hotkeyEnabled, forKey: Keys.hotkeyEnabled) }
    }
    /// Virtual key code for the toggle hotkey (Carbon `kVK_*`). Default 45 = "N".
    @Published var hotkeyKeyCode: Int {
        didSet { defaults.set(hotkeyKeyCode, forKey: Keys.hotkeyKeyCode) }
    }
    /// Carbon modifier mask (`cmdKey | optionKey | …`). Default ⌥⌘.
    @Published var hotkeyModifiers: Int {
        didSet { defaults.set(hotkeyModifiers, forKey: Keys.hotkeyModifiers) }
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
        showFormatter = defaults.object(forKey: Keys.showFormatter) as? Bool ?? true
        clipboardLimit = defaults.object(forKey: Keys.clipboardLimit) as? Int ?? 100
        persistClipboard = defaults.object(forKey: Keys.persistClipboard) as? Bool ?? false
        hotkeyEnabled = defaults.object(forKey: Keys.hotkeyEnabled) as? Bool ?? true
        // Default toggle hotkey: ⌥⌘N (optionKey | cmdKey, key code 45 = "N").
        hotkeyKeyCode = defaults.object(forKey: Keys.hotkeyKeyCode) as? Int ?? 45
        hotkeyModifiers = defaults.object(forKey: Keys.hotkeyModifiers) as? Int ?? (2048 | 256)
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
    static let showFormatter = "showFormatter"
    static let clipboardLimit = "clipboardLimit"
    static let persistClipboard = "persistClipboard"
    static let hotkeyEnabled = "hotkeyEnabled"
    static let hotkeyKeyCode = "hotkeyKeyCode"
    static let hotkeyModifiers = "hotkeyModifiers"
}
