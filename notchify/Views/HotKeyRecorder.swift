import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Carbon ⇄ Cocoa hotkey helpers

enum HotKey {
    /// Translate Cocoa modifier flags to the Carbon mask `RegisterEventHotKey` wants.
    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> Int {
        var mask = 0
        if flags.contains(.command)  { mask |= cmdKey }
        if flags.contains(.option)   { mask |= optionKey }
        if flags.contains(.control)  { mask |= controlKey }
        if flags.contains(.shift)    { mask |= shiftKey }
        return mask
    }

    /// `⌃⌥⇧⌘` glyphs for a Carbon modifier mask, in the conventional order.
    static func modifierSymbols(_ carbon: Int) -> String {
        var s = ""
        if carbon & controlKey != 0 { s += "⌃" }
        if carbon & optionKey  != 0 { s += "⌥" }
        if carbon & shiftKey   != 0 { s += "⇧" }
        if carbon & cmdKey     != 0 { s += "⌘" }
        return s
    }

    /// A readable label for the full combo, e.g. "⌥⌘N".
    static func displayString(keyCode: Int, modifiers: Int) -> String {
        modifierSymbols(modifiers) + keyName(keyCode)
    }

    /// Human-readable name for a Carbon virtual key code. Covers the ANSI letters,
    /// digits, and the common named keys; falls back to the raw code.
    static func keyName(_ code: Int) -> String {
        if let name = names[code] { return name }
        return "key \(code)"
    }

    private static let names: [Int: String] = [
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
        kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
        kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
        kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
        kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
        kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
        kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
        kVK_ANSI_8: "8", kVK_ANSI_9: "9",
        kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab",
        kVK_Escape: "Esc", kVK_ANSI_Period: ".", kVK_ANSI_Comma: ",",
        kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Quote: "'", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
        kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_Grave: "`",
    ]
}

// MARK: - Recorder control

/// A small click-to-record control. Click it, press a modifier+key combo, and it
/// writes the new key code + Carbon modifiers back into `NotchSettings`. Requires
/// at least one modifier so the shortcut can't collide with plain typing.
struct HotKeyRecorderField: NSViewRepresentable {
    @ObservedObject var settings: NotchSettings

    func makeNSView(context: Context) -> RecorderView {
        let v = RecorderView()
        v.settings = settings
        return v
    }

    func updateNSView(_ nsView: RecorderView, context: Context) {
        nsView.settings = settings
        nsView.refreshTitle()
    }

    final class RecorderView: NSButton {
        weak var settings: NotchSettings?
        private var recording = false

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            bezelStyle = .rounded
            setButtonType(.momentaryPushIn)
            target = self
            action = #selector(beginRecording)
            refreshTitle()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func refreshTitle() {
            guard !recording, let settings else { return }
            title = HotKey.displayString(keyCode: settings.hotkeyKeyCode,
                                         modifiers: settings.hotkeyModifiers)
        }

        @objc private func beginRecording() {
            recording = true
            title = "Type shortcut…"
            window?.makeFirstResponder(self)
        }

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            guard recording, let settings else { super.keyDown(with: event); return }
            let carbon = HotKey.carbonModifiers(from: event.modifierFlags)
            // Need at least one modifier; otherwise keep waiting.
            guard carbon != 0 else { return }
            settings.hotkeyKeyCode = Int(event.keyCode)
            settings.hotkeyModifiers = carbon
            recording = false
            refreshTitle()
            window?.makeFirstResponder(nil)
        }

        override func resignFirstResponder() -> Bool {
            if recording { recording = false; refreshTitle() }
            return super.resignFirstResponder()
        }
    }
}
