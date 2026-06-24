import SwiftUI
import ServiceManagement

struct ContentView: View {
    @State private var launchAtLogin = false

    var body: some View {
        VStack(spacing: 0) {
            brandHeader
            TabView {
                GeneralTab(launchAtLogin: $launchAtLogin)
                    .tabItem { Label("General", systemImage: "gearshape") }

                ToolboxTab()
                    .tabItem { Label("Toolbox", systemImage: "wrench.and.screwdriver") }
            }
        }
        .frame(width: 460, height: 380)
        .onAppear {
            if #available(macOS 13.0, *) {
                launchAtLogin = (SMAppService.mainApp.status == .enabled)
            }
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            Image("BSMark")
                .resizable()
                .frame(width: 34, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("notchify")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Link("A developer tool by Binary Semaphore",
                     destination: URL(string: "https://binarysemaphore.com")!)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @Binding var launchAtLogin: Bool
    @StateObject private var settings = NotchSettings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newVal in
                        if #available(macOS 13.0, *) {
                            try? newVal
                                ? SMAppService.mainApp.register()
                                : SMAppService.mainApp.unregister()
                        }
                    }
            }

            Section("Behaviour") {
                Toggle("Expand on hover", isOn: $settings.expandOnHover)
                Toggle("Keep panel pinned open", isOn: $settings.isPinned)
                HStack {
                    Text("Auto-collapse delay")
                    Spacer()
                    Text(settings.collapseDelay == 0 ? "Instant" : "\(String(format: "%.1f", settings.collapseDelay))s")
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .trailing)
                }
                Slider(value: $settings.collapseDelay, in: 0...3, step: 0.05)
            }

            Section("Global Shortcut") {
                Toggle("Toggle panel with a hotkey", isOn: $settings.hotkeyEnabled)
                if settings.hotkeyEnabled {
                    HStack {
                        Text("Shortcut")
                        Spacer()
                        HotKeyRecorderField(settings: settings)
                            .frame(width: 120, height: 24)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

// MARK: - Toolbox

private struct ToolboxTab: View {
    @StateObject private var settings = NotchSettings.shared

    var body: some View {
        Form {
            Section("Panes") {
                Toggle("File Shelf", isOn: $settings.showFileShelf)
                Toggle("Clipboard", isOn: $settings.showClipboard)
                Toggle("Format — JSON, Base64, URL", isOn: $settings.showFormatter)
                Toggle("Dev Tools — color picker, generators, port peek", isOn: $settings.showTools)
                Toggle("Camera", isOn: $settings.showCameraMirror)
            }

            Section("Clipboard") {
                Picker("History limit", selection: $settings.clipboardLimit) {
                    Text("50").tag(50)
                    Text("100").tag(100)
                    Text("500").tag(500)
                    Text("Unlimited").tag(0)
                }
                Toggle("Remember history across restarts", isOn: $settings.persistClipboard)
                Button("Clear history") { ClipboardMonitor.shared.clearAll() }
            }

            Section {
                Text("Each enabled pane shows as a tab when you hover the notch. Camera asks for permission the first time you open it. Clipboard history stays on this Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
