import SwiftUI
import AppKit

// MARK: - Pure text transforms (unit-tested)

/// Stateless text transforms used by the Format pane. All throwing functions
/// surface a readable message on bad input so the UI can show it directly.
enum TextFormat {
    struct FormatError: Error { let message: String }

    // JSON ------------------------------------------------------------------

    static func prettyJSON(_ input: String) throws -> String {
        try reserialize(input, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    static func minifyJSON(_ input: String) throws -> String {
        try reserialize(input, options: [.withoutEscapingSlashes])
    }

    private static func reserialize(_ input: String,
                                    options: JSONSerialization.WritingOptions) throws -> String {
        guard let data = input.data(using: .utf8) else {
            throw FormatError(message: "Not valid text")
        }
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            throw FormatError(message: "Invalid JSON")
        }
        let out = try JSONSerialization.data(withJSONObject: object, options: options)
        return String(decoding: out, as: UTF8.self)
    }

    // Base64 ----------------------------------------------------------------

    static func base64Encode(_ input: String) -> String {
        Data(input.utf8).base64EncodedString()
    }

    static func base64Decode(_ input: String) throws -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: trimmed) else {
            throw FormatError(message: "Invalid Base64")
        }
        guard let str = String(data: data, encoding: .utf8) else {
            throw FormatError(message: "Decoded bytes aren't valid UTF-8")
        }
        return str
    }

    // URL -------------------------------------------------------------------

    static func urlEncode(_ input: String) -> String {
        // Component encoding (like JS `encodeURIComponent`): percent-encode
        // everything except the RFC 3986 unreserved set. `.urlQueryAllowed` is wrong
        // here — it leaves query sub-delimiters (& = + / ?) literal, so an encoded
        // value would break when placed in a URL.
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return input.addingPercentEncoding(withAllowedCharacters: allowed) ?? input
    }

    static func urlDecode(_ input: String) throws -> String {
        guard let out = input.removingPercentEncoding else {
            throw FormatError(message: "Invalid percent-encoding")
        }
        return out
    }
}

// MARK: - Format pane

struct FormatPane: View {
    enum Mode: String, CaseIterable, Identifiable {
        case json = "JSON", base64 = "Base64", url = "URL"
        var id: String { rawValue }
    }

    @State private var mode: Mode = .json
    @State private var text = ""
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: mode) { _, _ in error = nil }

            editor

            HStack(spacing: 6) {
                actionButtons
                Spacer(minLength: 0)
                ToolButton(icon: "doc.on.doc", help: "Copy result") { copy() }
                ToolButton(icon: "xmark", help: "Clear") { text = ""; error = nil }
            }

            if let error {
                Text(error)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.brandCoral)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.15), value: toast)
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.ink.opacity(0.04))
            if text.isEmpty {
                Text("Paste here")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.ink.opacity(0.3))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .allowsHitTesting(false)
            }
            PlainTextEditor(text: $text)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var actionButtons: some View {
        switch mode {
        case .json:
            pillButton("Pretty") { run { try TextFormat.prettyJSON(text) } }
            pillButton("Minify") { run { try TextFormat.minifyJSON(text) } }
        case .base64:
            pillButton("Encode") { run { TextFormat.base64Encode(text) } }
            pillButton("Decode") { run { try TextFormat.base64Decode(text) } }
        case .url:
            pillButton("Encode") { run { TextFormat.urlEncode(text) } }
            pillButton("Decode") { run { try TextFormat.urlDecode(text) } }
        }
    }

    private func pillButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.ink.opacity(0.8))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    /// Run a transform, replacing the text in place or surfacing the error.
    private func run(_ transform: () throws -> String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            text = try transform()
            error = nil
        } catch let e as TextFormat.FormatError {
            error = e.message
        } catch {
            self.error = "Could not transform"
        }
    }

    private func copy() {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toast = "Copied"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if toast == "Copied" { toast = nil }
        }
    }
}

// MARK: - Plain-text editor (NSTextView)

/// A monospaced, plain-text editor backed by `NSTextView`. SwiftUI's `TextEditor`
/// inherits macOS's automatic quote/dash substitution, which silently turns typed
/// `"` into curly quotes and breaks JSON. This disables all substitutions so what
/// you type (or paste) is exactly what gets transformed. Text color uses
/// `labelColor`, so it follows the light/dark appearance like the rest of the panel.
struct PlainTextEditor: NSViewRepresentable {
    @Binding var text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        guard let tv = scroll.documentView as? NSTextView else { return scroll }
        tv.delegate = context.coordinator
        tv.isRichText = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.allowsUndo = true
        tv.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        tv.textColor = .labelColor
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 4, height: 6)
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let tv = nsView.documentView as? NSTextView else { return }
        if tv.string != text { tv.string = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        private let parent: PlainTextEditor
        init(_ parent: PlainTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}
