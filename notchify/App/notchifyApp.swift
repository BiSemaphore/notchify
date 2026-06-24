import SwiftUI
import AppKit

@main
struct NotchifyApp: App {
    @NSApplicationDelegateAdaptor(NotchAppDelegate.self) var appDelegate

    var body: some Scene {
        // No standard app windows; overlay is managed by AppDelegate/NotchWindowManager
        Settings {
            ContentView()
        }
    }
}

final class NotchAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var windowManager: NotchWindowManager?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // Hide from Dock and Cmd-Tab
        windowManager = NotchWindowManager()
        windowManager?.showOverlay()
        _ = HotKeyManager.shared   // register the global toggle hotkey
        NotificationCenter.default.addObserver(
            self, selector: #selector(openSettings),
            name: .notchOpenSettings, object: nil
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        windowManager?.tearDown()
    }

    /// Accessory (LSUIElement) apps can't rely on the standard `showSettingsWindow:`
    /// action, so manage the Settings window directly.
    @objc func openSettings() {
        // Defer to the next runloop tick: when invoked from inside a click on the
        // status-bar-level overlay window, presenting synchronously gets swallowed
        // (the overlay reclaims key). A tick later the event has finished and the
        // window shows reliably.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NSApp.setActivationPolicy(.regular)

            if self.settingsWindow == nil {
                let win = NSWindow(
                    contentRect: NSRect(x: 0, y: 0, width: 460, height: 380),
                    styleMask: [.titled, .closable, .miniaturizable],
                    backing: .buffered,
                    defer: false
                )
                win.title = "notchify Settings"
                win.contentView = NSHostingView(rootView: ContentView())
                win.isReleasedWhenClosed = false
                win.delegate = self
                win.level = .floating   // above editor/normal windows so it's visible
                // Follow the user to whatever Space/display they're on, so it never
                // opens off-screen on a multi-monitor setup.
                win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
                self.settingsWindow = win
            }
            // Center on the screen under the cursor (where the user is looking).
            if let win = self.settingsWindow {
                let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
                    ?? NSScreen.main
                if let vis = screen?.visibleFrame {
                    let s = win.frame.size
                    win.setFrameOrigin(NSPoint(x: vis.midX - s.width / 2, y: vis.midY - s.height / 2))
                }
            }
            NSApp.activate(ignoringOtherApps: true)
            self.settingsWindow?.makeKeyAndOrderFront(nil)
            self.settingsWindow?.orderFrontRegardless()
        }
    }

    func windowWillClose(_ notification: Notification) {
        // Back to a menu-bar-less accessory app once Settings is dismissed.
        NSApp.setActivationPolicy(.accessory)
    }
}

