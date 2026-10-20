import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Brand accent

extension Color {
    /// Binary Semaphore coral, used sparingly as the single accent.
    static let brandCoral = Color(red: 1.0, green: 0.45, blue: 0.38)

    /// Panel background: white in light mode, near-black in dark. Follows the system.
    static let surface = Color("PanelSurface")
    /// Panel foreground (text, icons, hairlines): black in light mode, white in dark.
    /// Used with `.opacity(_:)` throughout, mirroring the previous `Color.ink.opacity(_:)`.
    static let ink = Color("PanelInk")
}

// MARK: - Pointer cursor on hover (for any tappable control)

extension View {
    /// Shows the pointing-hand cursor while hovering, so controls read as clickable.
    ///
    /// Uses `onContinuousHover` (macOS 13+; the app targets 14), not `.onHover` or an
    /// `NSCursor.push()/pop()` one-shot. AppKit re-sets the cursor to the arrow on
    /// every mouse-moved event, so a cursor set only on enter is overridden within a
    /// frame and effectively never shows. `onContinuousHover` fires on each move while
    /// inside the view, so we re-assert the hand continuously; the guard skips
    /// redundant work when it's already set. On exit we restore the arrow.
    ///
    /// Pattern from the widely-used community gist:
    /// https://gist.github.com/Amzd/cb8ba40625aeb6a015101d357acaad88
    func pointerCursor() -> some View {
        onContinuousHover { phase in
            switch phase {
            case .active:
                if NSCursor.current != .pointingHand { NSCursor.pointingHand.set() }
            case .ended:
                NSCursor.arrow.set()
            }
        }
    }
}

// MARK: - Root overlay view

struct NotchOverlayView: View {
    /// Driven by the window manager's hover detection.
    @State private var isExpanded = false
    @State private var copiedIndex: Int? = nil
    @State private var dropTargeted = false
    @State private var tab: DevTab = .shelf
    @State private var brandHover = false
    /// nil = "All"; otherwise filter the clipboard list to this kind.
    @State private var clipFilter: ClipKind? = nil
    /// Free-text search over the clipboard history.
    @State private var clipSearch = ""

    @StateObject private var clip     = ClipboardMonitor.shared
    @StateObject private var shelf    = FileShelfStore.shared
    @StateObject private var settings = NotchSettings.shared

    enum DevTab: String, CaseIterable, Identifiable {
        case shelf, clipboard, format, tools, camera
        var id: String { rawValue }
        var title: String {
            switch self {
            case .shelf: return "Shelf"
            case .clipboard: return "Clipboard"
            case .format: return "Format"
            case .tools: return "Tools"
            case .camera: return "Camera"
            }
        }
        var icon: String {
            switch self {
            case .shelf: return "tray.full"
            case .clipboard: return "doc.on.clipboard"
            case .format: return "curlybraces"
            case .tools: return "wrench.and.screwdriver"
            case .camera: return "camera"
            }
        }
        func isEnabled(_ s: NotchSettings) -> Bool {
            switch self {
            case .shelf: return s.showFileShelf
            case .clipboard: return s.showClipboard
            case .format: return s.showFormatter
            case .tools: return s.showTools
            case .camera: return s.showCameraMirror
            }
        }
    }

    private var visibleTabs: [DevTab] { DevTab.allCases.filter { $0.isEnabled(settings) } }
    private var activeTab: DevTab { tab.isEnabled(settings) ? tab : (visibleTabs.first ?? .shelf) }

    var body: some View {
        ZStack(alignment: .top) {
            // Whole-window drop catcher: a file dragged onto the notch opens the
            // shelf and lands in it.
            Color.clear
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                    handleDrop(providers)
                }

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: settings.notchBandHeight)
                    .allowsHitTesting(false)

                if isExpanded {
                    card
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.9, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.94, anchor: .top))
                        ))
                } else {
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.36, dampingFraction: 0.82), value: isExpanded)
        .onChange(of: dropTargeted) { _, targeted in
            if targeted {
                if settings.showFileShelf { tab = .shelf }
                NotificationCenter.default.post(name: .notchRequestExpand, object: nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .notchExpand))   { _ in isExpanded = true }
        .onReceive(NotificationCenter.default.publisher(for: .notchCollapse)) { _ in isExpanded = false }
        .onReceive(NotificationCenter.default.publisher(for: .notchShowShelf)) { _ in
            if settings.showFileShelf { tab = .shelf }
        }
        .contextMenu {
            Button("Settings") { openSettingsWindow() }
            Button("Quit notchify") { NSApp.terminate(nil) }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            handled = true
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async { shelf.addFile(at: url) }
            }
        }
        return handled
    }

    // MARK: - Hover card (file shelf + clipboard)

    private var card: some View {
        // Every height is explicit, computed from the card's measured size, so the
        // tabs sit at the top, the footer sits at the bottom, and the pane fills the
        // exact space between them on every tab. (SwiftUI's implicit fill kept
        // collapsing the clipboard ScrollView to one row.)
        GeometryReader { g in
            // Exact heights that sum to g.size.height: vpad(13*2) + tab(30) +
            // spacing(10*2) + footer(22) + pane = g  →  pane = g - 95.
            let tabBarH: CGFloat = 30
            let footerH: CGFloat = 16
            let paneH = max(g.size.height - 26 - tabBarH - 20 - footerH, 100)
            VStack(spacing: 10) {
                tabBar
                    .frame(height: tabBarH)

                Group {
                    switch activeTab {
                    case .shelf:     shelfSection
                    case .clipboard: clipboardSection(paneHeight: paneH)
                    case .format:    FormatPane()
                    case .tools:     DevToolsPane()
                    case .camera:    CameraPane()
                    }
                }
                .frame(height: paneH, alignment: .topLeading)

                brandFooter
                    .frame(height: footerH)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(cardBackground)
        .overlay(
            // Highlight the whole card while a file is hovering over it.
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.ink.opacity(dropTargeted ? 0.35 : 0), lineWidth: 2)
                .padding(.horizontal, 8)
        )
        .padding(.horizontal, 8)
        .onAppear {
            if !tab.isEnabled(settings) { tab = visibleTabs.first ?? .shelf }
        }
    }

    /// Subtle "made by Binary Semaphore" mark + wordmark; links to the site, with a
    /// pointing-hand cursor + brighten + ↗ on hover so it reads as clickable. A gear
    /// on the right opens Settings.
    private var brandFooter: some View {
        // Side-by-side (not overlapping) so the gear's hit area is its own — a
        // full-width brand button used to swallow the gear click and open the site.
        HStack(spacing: 0) {
            Color.clear.frame(width: 16)   // balances the gear so the brand stays centered
            Spacer()
            Button {
                if let url = URL(string: "https://binarysemaphore.com") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Image("BSMark")
                        .resizable()
                        .frame(width: 12, height: 12)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    Image("BSWordmark")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 8)
                        .opacity(brandHover ? 0.9 : 0.5)
                    Image(systemName: "arrow.up.forward")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Color.ink.opacity(0.5))
                        .opacity(brandHover ? 1 : 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("binarysemaphore.com")
            .onHover { brandHover = $0 }
            .pointerCursor()
            .animation(.easeInOut(duration: 0.12), value: brandHover)
            Spacer()

            Group {
                Button { openSettingsWindow() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.ink.opacity(0.45))
                        .frame(width: 28, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Settings")
                .pointerCursor()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var tabBar: some View {
        HStack(spacing: 5) {
            Button {
                if let url = URL(string: "https://binarysemaphore.com") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Image("BSMark")
                    .resizable()
                    .frame(width: 20, height: 20)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("binarysemaphore.com")
            .pointerCursor()

            ForEach(visibleTabs) { item in
                Button {
                    tab = item
                } label: {
                    Text(item.title)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(activeTab == item ? Color.ink.opacity(0.9) : Color.ink.opacity(0.45))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(activeTab == item ? Color.ink.opacity(0.1) : Color.ink.opacity(0.04))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
    }

    private var shelfSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "tray.full")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.4))
                Text("SHELF")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .kerning(0.5)
                    .foregroundStyle(Color.ink.opacity(0.4))
                Spacer(minLength: 0)
                if !shelf.entries.isEmpty {
                    Text("\(shelf.entries.count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.3))
                    Button { shelf.clearAll() } label: {
                        Text("Clear")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.ink.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .pointerCursor()
                    .help("Remove all files from the shelf")
                }
            }

            if !shelf.entries.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shelf.entries) { entry in
                            fileChip(entry)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.horizontal, 1)
                }
                .frame(height: 72)
            }

            // Drop zone — fixed height so the footer pins cleanly to the card bottom.
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.ink.opacity(dropTargeted ? 0.06 : 0))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(dropTargeted ? Color.ink.opacity(0.45) : Color.ink.opacity(0.16))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    HStack(spacing: 6) {
                        Image(systemName: dropTargeted ? "arrow.down.circle.fill" : "arrow.down.doc")
                            .font(.system(size: 12, weight: .medium))
                        Text(dropTargeted ? "Release to add"
                                          : (shelf.entries.isEmpty ? "Drag files onto the notch" : "Drop more here"))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                    }
                    .foregroundStyle(dropTargeted ? Color.ink.opacity(0.65) : Color.ink.opacity(0.38))
                )
                .scaleEffect(dropTargeted ? 1.01 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.3, dampingFraction: 0.82), value: shelf.entries)
        .animation(.easeOut(duration: 0.16), value: dropTargeted)
    }

    private func fileChip(_ entry: ShelfEntry) -> some View {
        let url = URL(fileURLWithPath: entry.path)
        return VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.path))
                .resizable()
                .frame(width: 34, height: 34)
            Text(entry.fileName)
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(Color.ink.opacity(0.7))
                .frame(width: 64)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.ink.opacity(0.05))
        )
        .overlay(
            ShelfItemDragView(
                url: url,
                fileName: entry.fileName,
                onReveal: { shelf.revealInFinder(entry) },
                onRemove: { shelf.remove(id: entry.id) }
            )
        )
    }

    private func clipboardSection(paneHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.ink.opacity(0.4))
                Text("CLIPBOARD")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .kerning(0.5)
                    .foregroundStyle(Color.ink.opacity(0.4))
                Spacer(minLength: 0)
                if !clip.history.isEmpty {
                    Text("\(clip.history.count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.3))
                }
            }

            if clip.history.isEmpty {
                Text("Nothing copied yet")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.ink.opacity(0.4))
                    .padding(.vertical, 6)
                Spacer(minLength: 0)
            } else {
                clipSearchField
                filterTagRow

                let items = filteredHistory
                if items.isEmpty {
                    Text(clipSearch.isEmpty
                         ? "No \(clipFilter?.rawValue.lowercased() ?? "items")"
                         : "No matches")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.ink.opacity(0.4))
                        .padding(.vertical, 6)
                    Spacer(minLength: 0)
                } else {
                    // Explicit height (pane minus the header + search + tag row) so the
                    // list fills the available space and scrolls, instead of collapsing.
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 6) {
                            ForEach(items, id: \.0) { index, item in
                                clipboardRow(index: index, item: item)
                            }
                        }
                    }
                    .frame(height: max(paneHeight - 92, 60))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// "All" plus only the kinds present in the current history.
    private var presentKinds: [ClipKind] {
        let present = Set(clip.history.map { ClipKind.of($0) })
        return ClipKind.allCases.filter { present.contains($0) }
    }

    private var filteredHistory: [(Int, String)] {
        let query = clipSearch.trimmingCharacters(in: .whitespaces)
        return clip.history.enumerated().compactMap { idx, item in
            if !query.isEmpty, !item.localizedCaseInsensitiveContains(query) { return nil }
            if let filter = clipFilter, ClipKind.of(item) != filter { return nil }
            return (idx, item)
        }
    }

    private var clipSearchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.ink.opacity(0.3))
            TextField("Search", text: $clipSearch)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(Color.ink.opacity(0.8))
            if !clipSearch.isEmpty {
                Button { clipSearch = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.ink.opacity(0.3))
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help("Clear search")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.ink.opacity(0.05))
        )
    }

    private var filterTagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterTag(title: "All", kind: nil)
                ForEach(presentKinds) { kind in
                    filterTag(title: kind.rawValue, kind: kind)
                }
            }
            .padding(.horizontal, 1)
        }
    }

    private func filterTag(title: String, kind: ClipKind?) -> some View {
        let selected = clipFilter == kind
        return Button { clipFilter = kind } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(selected ? Color.ink.opacity(0.9) : Color.ink.opacity(0.5))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.ink.opacity(selected ? 0.12 : 0.05)))
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    private func clipboardRow(index: Int, item: String) -> some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item, forType: .string)
            copiedIndex = index
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                if copiedIndex == index { copiedIndex = nil }
            }
        } label: {
            HStack(spacing: 8) {
                Text(item.trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .foregroundStyle(Color.ink.opacity(0.78))
                Spacer(minLength: 4)
                Image(systemName: copiedIndex == index ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(copiedIndex == index ? Color.ink.opacity(0.75) : Color.ink.opacity(0.28))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.ink.opacity(0.05))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    // MARK: - Shared chrome

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.ink.opacity(0.08), lineWidth: 0.5)
            )
    }

    private func openSettingsWindow() {
        // Post a notification the AppDelegate observes, instead of casting
        // NSApp.delegate (which can fail silently and drop the request).
        NotificationCenter.default.post(name: .notchOpenSettings, object: nil)
    }
}

// MARK: - File drag source (drag a shelf item out into other apps)

/// Drags a real file out of the shelf using `NSFilePromiseProvider`, the
/// Apple-recommended mechanism for cross-app file dragging (works with Finder,
/// Mail, Messages, and Chromium/Electron apps like WhatsApp). Signatures match
/// AppKit's `NSFilePromiseProvider.h`.
struct ShelfItemDragView: NSViewRepresentable {
    let url: URL
    let fileName: String
    let onReveal: () -> Void
    let onRemove: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = DragSourceView(frame: .zero)
        view.update(url: url, fileName: fileName, onReveal: onReveal, onRemove: onRemove)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? DragSourceView)?.update(url: url, fileName: fileName, onReveal: onReveal, onRemove: onRemove)
    }

    /// A file promise that also carries the shelf file's URL. Chromium-based targets
    /// (Chrome, Slack, VS Code and other Electron apps) ignore promise-only drags, so a
    /// drop there did nothing; they read the plain file URL instead. Finder and Mail
    /// still get the promise. The drag only allows .copy, so the original never moves.
    final class FileURLPromiseProvider: NSFilePromiseProvider {
        var fileURL: URL?

        override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
            super.writableTypes(for: pasteboard) + (fileURL == nil ? [] : [.fileURL])
        }

        override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
            if type == .fileURL, let fileURL {
                return (fileURL as NSURL).pasteboardPropertyList(forType: .fileURL)
            }
            return super.pasteboardPropertyList(forType: type)
        }
    }

    final class DragSourceView: NSView, NSDraggingSource, NSFilePromiseProviderDelegate {
        private var fileURL = URL(fileURLWithPath: "/")
        private var onReveal: (() -> Void)?
        private var onRemove: (() -> Void)?
        private let workQueue = OperationQueue()
        private let removeButton = NSButton()
        private var trackingArea: NSTrackingArea?

        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            configureRemoveButton()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        private func configureRemoveButton() {
            removeButton.image = NSImage(systemSymbolName: "xmark.circle.fill",
                                         accessibilityDescription: "Remove from shelf")
            removeButton.imagePosition = .imageOnly
            removeButton.isBordered = false
            removeButton.bezelStyle = .regularSquare
            removeButton.contentTintColor = NSColor(white: 0, alpha: 0.55)
            removeButton.target = self
            removeButton.action = #selector(removeAction)
            removeButton.isHidden = true
            removeButton.refusesFirstResponder = true
            removeButton.toolTip = "Remove from shelf"
            removeButton.translatesAutoresizingMaskIntoConstraints = false
            addSubview(removeButton)
            NSLayoutConstraint.activate([
                removeButton.topAnchor.constraint(equalTo: topAnchor, constant: 3),
                removeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -3),
                removeButton.widthAnchor.constraint(equalToConstant: 15),
                removeButton.heightAnchor.constraint(equalToConstant: 15),
            ])
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(rect: .zero,
                                     options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                     owner: self, userInfo: nil)
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) { removeButton.isHidden = false }
        override func mouseExited(with event: NSEvent)  { removeButton.isHidden = true }

        func update(url: URL, fileName: String, onReveal: @escaping () -> Void, onRemove: @escaping () -> Void) {
            self.fileURL = url
            self.onReveal = onReveal
            self.onRemove = onRemove
            self.toolTip = fileName   // NSView.toolTip — readable full name on hover
        }

        // The panel opens on hover without becoming active, so the press that starts a
        // drag is a first click into an inactive window. Plain NSViews refuse that click
        // (it only activates the window), and the drag never began.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        // Accept the click so the view receives the subsequent drag.
        override func mouseDown(with event: NSEvent) {}

        override func mouseDragged(with event: NSEvent) {
            let type = UTType(filenameExtension: fileURL.pathExtension) ?? .data
            let provider = FileURLPromiseProvider(fileType: type.identifier, delegate: self)
            provider.fileURL = fileURL
            let item = NSDraggingItem(pasteboardWriter: provider)

            let icon = NSWorkspace.shared.icon(forFile: fileURL.path)
            icon.size = NSSize(width: 40, height: 40)
            item.setDraggingFrame(NSRect(x: (bounds.width - 40) / 2, y: (bounds.height - 40) / 2,
                                         width: 40, height: 40),
                                  contents: icon)

            beginDraggingSession(with: [item], event: event, source: self)
        }

        // MARK: NSDraggingSource

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            .copy
        }

        // MARK: NSFilePromiseProviderDelegate

        func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider,
                                 fileNameForType fileType: String) -> String {
            fileURL.lastPathComponent
        }

        func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider,
                                 writePromiseTo url: URL,
                                 completionHandler: @escaping (Error?) -> Void) {
            let source = fileURL
            do {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
                try FileManager.default.copyItem(at: source, to: url)
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }

        func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
            workQueue
        }

        // MARK: Context menu

        override func menu(for event: NSEvent) -> NSMenu? {
            let menu = NSMenu()
            menu.addItem(withTitle: "Reveal in Finder", action: #selector(revealAction), keyEquivalent: "")
                .target = self
            menu.addItem(withTitle: "Remove", action: #selector(removeAction), keyEquivalent: "")
                .target = self
            return menu
        }

        @objc private func revealAction() { onReveal?() }
        @objc private func removeAction() { onRemove?() }
    }
}

// MARK: - Notification names

extension Notification.Name {
    static let notchExpand        = Notification.Name("NotchExpandNotification")
    static let notchCollapse      = Notification.Name("NotchCollapseNotification")
    static let notchRequestExpand = Notification.Name("NotchRequestExpandNotification")
    static let notchOpenSettings  = Notification.Name("NotchOpenSettingsNotification")
    static let notchToggle        = Notification.Name("NotchToggleNotification")
    static let notchShowShelf     = Notification.Name("NotchShowShelfNotification")
    static let notchSamplingBegan = Notification.Name("NotchSamplingBeganNotification")
    static let notchSamplingEnded = Notification.Name("NotchSamplingEndedNotification")
}
