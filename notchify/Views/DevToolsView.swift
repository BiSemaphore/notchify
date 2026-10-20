import SwiftUI
import AppKit

// MARK: - Tool button (icon with hover highlight + pointer cursor)

struct ToolButton: View {
    let icon: String
    let help: String
    var fill: Bool = false   // expand to share the row width evenly
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.ink.opacity(hovering ? 0.95 : 0.65))
                .frame(maxWidth: fill ? .infinity : nil)
                .frame(width: fill ? nil : 34, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.ink.opacity(hovering ? 0.1 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
        .pointerCursor()
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

// MARK: - Tools pane (color picker, generators, port peek)

struct DevToolsPane: View {
    @State private var toast: String?
    @State private var pickedColor: NSColor?
    @State private var portText = ""
    @State private var portResults: [PortProcess] = []
    @State private var portChecked = false

    var body: some View {
        // Spacing is tight on purpose: with a color picked and a port result showing,
        // anything looser overflows the card's fixed pane height into the footer.
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("ACTIONS")
            // Full-width toolbar: color picker, divider, generators, evenly spaced.
            HStack(spacing: 4) {
                ToolButton(icon: "eyedropper", help: "Pick a color from anywhere on screen", fill: true) {
                    ScreenColorPicker.pick { color in if let color { pickedColor = color } }
                }
                Divider().frame(height: 18).opacity(0.15)
                ToolButton(icon: "barcode", help: "Copy a UUID", fill: true) { copy(UUID().uuidString, "UUID") }
                ToolButton(icon: "calendar", help: "Copy ISO 8601 timestamp", fill: true) {
                    copy(ISO8601DateFormatter().string(from: Date()), "Timestamp")
                }
                ToolButton(icon: "clock", help: "Copy Unix epoch", fill: true) {
                    copy(String(Int(Date().timeIntervalSince1970)), "Epoch")
                }
                ToolButton(icon: "shuffle", help: "Copy random hex", fill: true) { copy(randomHex(16), "Random hex") }
                ToolButton(icon: "text.alignleft", help: "Copy Lorem ipsum", fill: true) { copy(Self.lorem, "Lorem") }
            }
            .padding(5)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.ink.opacity(0.04))
            )

            // Last picked color, ready to copy.
            colorResult

            sectionLabel("PORT")
            portSection

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .animation(.easeInOut(duration: 0.15), value: pickedColor)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .kerning(0.5)
            .foregroundStyle(Color.ink.opacity(0.35))
    }

    @ViewBuilder
    private var colorResult: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(pickedColor.map { Color(nsColor: $0) } ?? Color.ink.opacity(0.05))
                .frame(width: 26, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.ink.opacity(0.1)))
            if let color = pickedColor {
                Button { copy(hexString(from: color), "Hex") } label: {
                    Text(hexString(from: color))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.ink.opacity(0.82))
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Copy hex")
            } else {
                Text("No color picked")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.35))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Port peek

    private var portSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Text("127.0.0.1:")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.ink.opacity(0.35))
                    TextField(Self.defaultPort, text: $portText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.ink.opacity(0.85))
                        .onSubmit(checkPort)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.ink.opacity(0.18), lineWidth: 1)
                        )
                )

                ToolButton(icon: "magnifyingglass", help: "Check what's listening on this port",
                           action: checkPort)
            }

            if portChecked {
                if portResults.isEmpty {
                    Text(verbatim: "Nothing listening on port " + (portText.isEmpty ? Self.defaultPort : portText))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.4))
                        .padding(.top, 2)
                } else {
                    ForEach(portResults) { proc in
                        HStack(spacing: 8) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 5))
                                .foregroundStyle(.green.opacity(0.7))
                            Text(proc.command)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.ink.opacity(0.82))
                            Text(verbatim: String(proc.pid))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(Color.ink.opacity(0.4))
                            Spacer(minLength: 0)
                            Button {
                                PortPeek.kill(proc.pid) { checkPort() }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color.ink.opacity(0.55))
                            }
                            .buttonStyle(.plain)
                            .pointerCursor()
                            .help("Kill PID " + String(proc.pid))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.ink.opacity(0.04)))
                    }
                }
            }
        }
    }

    private func checkPort() {
        // An empty field shows the "3000" placeholder, so search that rather than
        // silently doing nothing.
        let typed = portText.trimmingCharacters(in: .whitespaces)
        guard let port = Int(typed.isEmpty ? Self.defaultPort : typed), port > 0 else { return }
        PortPeek.processes(onPort: port) { results in
            portResults = results
            portChecked = true
        }
    }

    // MARK: Helpers

    private func copy(_ value: String, _ label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        showToast("\(label) copied")
    }

    private func showToast(_ message: String) {
        toast = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if toast == message { toast = nil }
        }
    }

    private func randomHex(_ bytes: Int) -> String {
        (0..<bytes).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    private static let defaultPort = "3000"
    private static let lorem = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua."

}

// MARK: - Camera pane

struct CameraPane: View {
    @StateObject private var camera = CameraMirrorService.shared

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.ink.opacity(0.06))
                if camera.permission == .granted, camera.isPreviewRunning {
                    CameraPreviewView(session: camera.session)
                        .scaleEffect(x: -1, y: 1)   // mirror, like a front camera
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    placeholder
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if camera.permission == .denied {
                Button {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Text("Open Privacy Settings")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.8))
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .onAppear { camera.requestAccessAndStart() }
        .onDisappear { camera.stopPreview() }
    }

    @ViewBuilder
    private var placeholder: some View {
        VStack(spacing: 8) {
            Image(systemName: camera.permission == .denied ? "video.slash" : "camera")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Color.ink.opacity(0.3))
            Text(camera.permission == .denied ? "Camera access denied" : "Starting camera…")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.ink.opacity(0.4))
        }
    }
}

// MARK: - Screen color sampler (verified NSColorSampler API)

enum ScreenColorPicker {
    private static var sampler: NSColorSampler?

    static func pick(_ completion: @escaping (NSColor?) -> Void) {
        let s = NSColorSampler()
        sampler = s   // hold a reference until the async selection returns
        // The cursor leaves the card to sample; tell the window to stay open so the
        // picked color is still on screen afterwards.
        NotificationCenter.default.post(name: .notchSamplingBegan, object: nil)
        s.show { color in
            sampler = nil
            NotificationCenter.default.post(name: .notchSamplingEnded, object: nil)
            completion(color)
        }
    }
}

func hexString(from color: NSColor) -> String {
    let c = color.usingColorSpace(.sRGB) ?? color
    let r = Int(round(c.redComponent * 255))
    let g = Int(round(c.greenComponent * 255))
    let b = Int(round(c.blueComponent * 255))
    return String(format: "#%02X%02X%02X", r, g, b)
}
