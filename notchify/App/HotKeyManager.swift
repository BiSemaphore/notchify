import AppKit
import Carbon.HIToolbox
import Combine
import Foundation

/// Registers a single system-wide hotkey that toggles the notch panel.
///
/// Uses Carbon's `RegisterEventHotKey`, which — unlike an `NSEvent` global
/// key-down monitor — does **not** require the Accessibility / Input-Monitoring
/// permission. Key code and modifiers come from `NotchSettings` (Carbon masks:
/// `cmdKey`, `optionKey`, …), and the registration is rebuilt whenever those
/// preferences change. On fire it posts `.notchToggle`, which the window manager
/// observes.
final class HotKeyManager {
    static let shared = HotKeyManager()

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private let settings = NotchSettings.shared
    private var cancellables = Set<AnyCancellable>()

    // Four-char signature identifying our hotkey ("ntfy").
    private let signature = FourCharCode(0x6E746679)

    private init() {
        installHandler()
        register()

        // Rebuild the registration whenever the user changes the hotkey or toggles it.
        Publishers.Merge3(
            settings.$hotkeyEnabled.dropFirst().map { _ in () },
            settings.$hotkeyKeyCode.dropFirst().map { _ in () },
            settings.$hotkeyModifiers.dropFirst().map { _ in () }
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] in self?.register() }
        .store(in: &cancellables)
    }

    /// Install the application-level handler once; it posts `.notchToggle` on press.
    private func installHandler() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                NotificationCenter.default.post(name: .notchToggle, object: nil)
                return noErr
            },
            1, &eventType, nil, &eventHandler
        )
    }

    /// (Re)register the hotkey from current settings, or leave it off when disabled.
    private func register() {
        unregister()
        guard settings.hotkeyEnabled, settings.hotkeyKeyCode >= 0 else { return }
        let id = EventHotKeyID(signature: signature, id: 1)
        RegisterEventHotKey(
            UInt32(settings.hotkeyKeyCode),
            UInt32(settings.hotkeyModifiers),
            id,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }
}
