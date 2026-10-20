import AppKit
import Combine
import SwiftUI

// MARK: - NotchWindowManager

final class NotchWindowManager: NSObject {
    private var window: NotchWindow?
    private var hostingController: NSHostingController<NotchOverlayView>?
    private let settings = NotchSettings.shared
    private var mouseMonitor: Any?
    private var localMoveMonitor: Any?
    private var localClickMonitor: Any?
    private var globalClickMonitor: Any?
    private var isExpanded = false
    private var proximityWork: DispatchWorkItem?
    private var hoverIntentWork: DispatchWorkItem?
    private var collapseWorkItem: DispatchWorkItem?
    private var dragPollTimer: Timer?
    /// Set by the color picker: the card stays open with the cursor away from it,
    /// until the cursor comes back or the user clicks elsewhere.
    private var holdOpen = false
    private var samplingActive = false
    private var dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount

    /// How long the cursor must dwell on the notch before the panel opens. Short
    /// enough to feel instant for a deliberate hover, long enough that merely sweeping
    /// the cursor across the top-center doesn't pop the panel open over the tabs.
    private let hoverIntentDelay: TimeInterval = 0.16
    private var currentScreenID: String?
    private var settingsObserver: AnyCancellable?

    func showOverlay() {
        guard window == nil else { return }

        let hosting = NSHostingController(rootView: NotchOverlayView())
        hosting.view.wantsLayer = true

        let win = NotchWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isReleasedWhenClosed = false

        // Wrap the SwiftUI content in a passthrough container. While the panel is
        // collapsed the container reports no hit for clicks, so they fall through to
        // whatever sits below the notch (e.g. browser tabs) instead of being swallowed.
        // Drag-and-drop still lands: AppKit resolves dragging destinations against
        // registered views directly, not via hitTest.
        let container = PassthroughContentView(frame: .zero)
        container.wantsLayer = true
        hosting.view.frame = container.bounds
        hosting.view.autoresizingMask = [.width, .height]
        container.addSubview(hosting.view)
        win.contentView = container

        hostingController = hosting
        window = win

        syncScreenMetrics()
        observeSettings()
        applyAppearance()
        positionWindow(animated: false)
        win.alphaValue = 1
        win.orderFrontRegardless()
        startEventMonitoring()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        // A file dragged onto the notch asks the window to open the shelf.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRequestExpand),
            name: .notchRequestExpand,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSamplingBegan),
            name: .notchSamplingBegan,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSamplingEnded),
            name: .notchSamplingEnded,
            object: nil
        )
        // The global hotkey toggles the panel open/closed.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleToggle),
            name: .notchToggle,
            object: nil
        )
        // Follow system light/dark. A borderless status-bar window does not reliably
        // inherit the system appearance at launch, so set it explicitly and keep it in
        // sync when the user switches themes.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(systemAppearanceChanged),
            name: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )
    }

    /// Pin the overlay window to the current system appearance so its asset colors
    /// (PanelSurface / PanelInk) resolve light or dark to match the rest of macOS.
    private func applyAppearance() {
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        let isDark = style?.caseInsensitiveCompare("dark") == .orderedSame
        window?.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }

    @objc private func systemAppearanceChanged() {
        DispatchQueue.main.async { [weak self] in self?.applyAppearance() }
    }

    func tearDown() {
        stopEventMonitoring()
        collapseWorkItem?.cancel()
        NotificationCenter.default.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        settingsObserver?.cancel()
        settingsObserver = nil
        window?.orderOut(nil)
        window = nil
        hostingController = nil
    }

    // MARK: - Positioning

    private func positionWindow(animated: Bool) {
        guard let screen = overlayScreen(), let win = window else { return }
        // While collapsed, let clicks pass through to the app underneath everywhere
        // except the notch footprint itself — so the menu bar beside the notch and the
        // strip below it (the browser tabs) stay clickable, while a right-click / click
        // on the notch still works. While expanded the card is fully interactive.
        if let content = win.contentView as? PassthroughContentView {
            content.passesThroughClicks = !isExpanded
            content.interactiveRect = collapsedNotchFootprint(for: screen)
        }
        // Small pill when idle, larger card when hovered. The window grows downward
        // from the notch; the pill animates into the card.
        let size = isExpanded ? NotchMetrics.expandedSize(for: screen)
                              : NotchMetrics.collapsedSize(for: screen)
        let rect = frameRect(for: size, screen: screen)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                if self.isExpanded {
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.35, 1.0)  // spring-like expand
                } else {
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 0.55, 0.95) // snappy collapse
                }
                win.animator().setFrame(rect, display: true)
            }
        } else {
            win.setFrame(rect, display: true)
        }
    }

    private func frameRect(for size: NSSize, screen: NSScreen) -> NSRect {
        // Flush to the top edge: the window covers the notch band and the strip just
        // below it where the pill slides out on hover.
        let x = (NotchMetrics.centerX(for: screen) - size.width / 2).rounded()
        let y = (screen.frame.maxY - size.height).rounded()
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// The notch footprint expressed in the collapsed window's content coordinate
    /// space (non-flipped, origin bottom-left): the notch's own width, centered, in
    /// the top band. This is the only region that keeps intercepting clicks while the
    /// panel is idle. Kept in sync with `NotchMetrics.triggerRect` (screen space).
    private func collapsedNotchFootprint(for screen: NSScreen) -> NSRect {
        let content = NotchMetrics.collapsedSize(for: screen)
        let notchW = NotchMetrics.notchWidth(for: screen)
        let w = notchW > 0 ? notchW : min(content.width, 180)
        let h = max(NotchMetrics.notchHeight(for: screen), 24)
        return NSRect(x: (content.width - w) / 2, y: content.height - h, width: w, height: h)
    }

    private func observeSettings() {
        settingsObserver?.cancel()
        settingsObserver = settings.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in
                guard let self else { return }
                if self.settings.isPinned {
                    self.expand(animated: true)
                }
                self.positionWindow(animated: false)
            }
    }

    // MARK: - Event monitoring

    private func startEventMonitoring() {
        stopEventMonitoring()

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.handleMouseMoved()
        }
        // A global monitor never sees events delivered to this app. Once a click in the
        // card makes it the key window, cursor moves go to us instead, so without this
        // the card stayed open after the cursor left until another app took focus.
        localMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.handleMouseMoved()
            return event
        }

        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleMouseDown(at: NSEvent.mouseLocation)
            return event
        }

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            self?.handleMouseDown(at: NSEvent.mouseLocation)
            self?.startDragWatch()
        }
    }

    private func handleMouseMoved() {
        // Cheap early-out: while collapsed, ignore cursor movement that is nowhere
        // near the notch so we don't schedule proximity work across the whole screen.
        // The expand zone only reaches a few points below the pill, so a 120pt margin
        // never misses an approach.
        if !isExpanded, let win = window,
           NSEvent.mouseLocation.y < win.frame.minY - 120 {
            return
        }
        proximityWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.evaluateCursorProximity() }
        proximityWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.012, execute: work)
    }

    // MARK: - File drags toward the notch

    /// macOS opens Mission Control's Spaces bar as soon as a file drag enters the
    /// menu-bar band, and that overlay swallows the drop, so a file aimed at the notch
    /// never lands. Instead, while a file drag is in flight, open the shelf as soon as
    /// the cursor reaches the card's footprint, and the drop lands on the card below
    /// the menu bar. Polls only while the button is held, because another app's drag
    /// session doesn't reliably deliver drag events to global monitors.
    private func startDragWatch() {
        dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
        dragPollTimer?.invalidate()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] t in
            guard let self, NSEvent.pressedMouseButtons & 1 != 0 else {
                t.invalidate()
                return
            }
            self.evaluateFileDrag()
        }
        RunLoop.main.add(timer, forMode: .common)
        dragPollTimer = timer
    }

    private func evaluateFileDrag() {
        guard !isExpanded, settings.showFileShelf, let screen = overlayScreen() else { return }
        // A fresh drag rewrites the drag pasteboard; an unchanged count means this is a
        // window move or a selection, not a file someone is carrying.
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != dragChangeCountAtMouseDown,
              pasteboard.canReadObject(forClasses: [NSURL.self],
                                       options: [.urlReadingFileURLsOnly: true]),
              NotchMetrics.dragApproachRect(for: screen).contains(NSEvent.mouseLocation)
        else { return }
        NotificationCenter.default.post(name: .notchShowShelf, object: nil)
        expand(animated: true)
    }

    private func stopEventMonitoring() {
        dragPollTimer?.invalidate()
        dragPollTimer = nil
        proximityWork?.cancel()
        cancelExpandIntent()
        if let m = mouseMonitor {
            NSEvent.removeMonitor(m)
            mouseMonitor = nil
        }
        if let m = localMoveMonitor {
            NSEvent.removeMonitor(m)
            localMoveMonitor = nil
        }
        if let m = localClickMonitor {
            NSEvent.removeMonitor(m)
            localClickMonitor = nil
        }
        if let m = globalClickMonitor {
            NSEvent.removeMonitor(m)
            globalClickMonitor = nil
        }
    }

    private func evaluateCursorProximity() {
        guard let screen = overlayScreen(), let win = window else { return }
        let mouse = NSEvent.mouseLocation
        if screenIdentifier(for: screen) != currentScreenID {
            syncScreenMetrics()
            positionWindow(animated: false)
        }

        if settings.expandOnHover {
            if settings.isPinned {
                expand(animated: false)
                return
            }

            if isExpanded {
                // Generous keep-alive once the card is open so it doesn't flicker shut.
                if win.frame.insetBy(dx: -14, dy: -14).contains(mouse) {
                    holdOpen = false        // back on the card: normal hover rules again
                    expand(animated: true)  // no-op while open; just refreshes keep-alive
                } else if !holdOpen {
                    scheduleCollapseIfNeeded()
                }
            } else {
                // Collapsed: require a brief dwell on the notch before opening, so
                // sweeping the cursor across the top-center doesn't pop the panel open.
                if NotchMetrics.triggerRect(for: screen).contains(mouse) {
                    scheduleExpandIntent()
                } else {
                    cancelExpandIntent()
                    scheduleCollapseIfNeeded()
                }
            }
        } else if isExpanded, !win.frame.insetBy(dx: -8, dy: -8).contains(mouse) {
            scheduleCollapseIfNeeded()
        }
    }

    private func handleMouseDown(at point: NSPoint) {
        guard let win = window else { return }

        if isExpanded {
            // The click that picks a color lands outside the card; it is not a dismissal.
            if !win.frame.contains(point) && !settings.isPinned && !samplingActive {
                collapse(animated: true)
            }
            return
        }

        guard !settings.expandOnHover, win.frame.contains(point) else { return }
        expand(animated: true)
    }

    @objc private func handleRequestExpand() {
        expand(animated: true)
    }

    @objc private func handleSamplingBegan() {
        samplingActive = true
        holdOpen = true
        collapseWorkItem?.cancel()
    }

    @objc private func handleSamplingEnded() {
        // The picking click is still being delivered to the click monitors; let it
        // pass before outside clicks dismiss the card again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.samplingActive = false
        }
    }

    @objc private func handleToggle() {
        if isExpanded {
            collapse(animated: true)
        } else {
            expand(animated: true)
        }
    }

    /// Arm a one-shot timer that opens the panel only if the cursor is still on the
    /// notch when it fires. Re-arming is a no-op while a timer is already pending, so
    /// continuous hover doesn't keep resetting the dwell.
    private func scheduleExpandIntent() {
        guard !isExpanded, hoverIntentWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.hoverIntentWork = nil
            guard !self.isExpanded, let screen = self.overlayScreen(),
                  NotchMetrics.triggerRect(for: screen).contains(NSEvent.mouseLocation) else { return }
            self.expand(animated: true)
        }
        hoverIntentWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + hoverIntentDelay, execute: work)
    }

    private func cancelExpandIntent() {
        hoverIntentWork?.cancel()
        hoverIntentWork = nil
    }

    private func expand(animated: Bool) {
        collapseWorkItem?.cancel()
        cancelExpandIntent()
        guard !isExpanded else { return }
        isExpanded = true
        NotificationCenter.default.post(name: .notchExpand, object: nil)
        positionWindow(animated: animated)
    }

    private func collapse(animated: Bool) {
        collapseWorkItem?.cancel()
        guard !settings.isPinned else {
            if !isExpanded {
                isExpanded = true
                NotificationCenter.default.post(name: .notchExpand, object: nil)
                positionWindow(animated: animated)
            }
            return
        }
        guard isExpanded else { return }
        isExpanded = false
        holdOpen = false
        NotificationCenter.default.post(name: .notchCollapse, object: nil)
        positionWindow(animated: animated)
    }

    private func scheduleCollapseIfNeeded() {
        guard isExpanded, !settings.isPinned, !holdOpen else { return }

        collapseWorkItem?.cancel()
        let delay = settings.collapseDelay
        guard delay > 0 else {
            collapse(animated: true)
            return
        }

        let work = DispatchWorkItem { [weak self] in
            guard let self, let win = self.window, !self.holdOpen else { return }
            guard !win.frame.insetBy(dx: -10, dy: -10).contains(NSEvent.mouseLocation) else { return }
            self.collapse(animated: true)
        }
        collapseWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func syncScreenMetrics() {
        guard let screen = overlayScreen() else { return }
        currentScreenID = screenIdentifier(for: screen)
        settings.notchGapWidth = NotchMetrics.notchWidth(for: screen)
        settings.notchBandHeight = NotchMetrics.notchHeight(for: screen)
    }

    private func overlayScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        if let hoveredNotched = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) && NotchMetrics.hasNotch(on: $0) }) {
            return hoveredNotched
        }
        if let dedicatedNotchScreen = NSScreen.screens.first(where: { NotchMetrics.hasNotch(on: $0) }) {
            return dedicatedNotchScreen
        }
        if let hoveredScreen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) }) {
            return hoveredScreen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func screenIdentifier(for screen: NSScreen) -> String {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return number?.stringValue ?? NSStringFromRect(screen.frame)
    }

    // MARK: - Screen change

    @objc private func screensDidChange(_ note: Notification) {
        syncScreenMetrics()
        positionWindow(animated: false)
    }
}

// MARK: - Metrics

enum NotchMetrics {
    /// `true` on MacBook Pro / Air models with a hardware notch (macOS 13+).
    static func hasNotch(on screen: NSScreen) -> Bool {
        if #available(macOS 13.0, *) {
            return screen.safeAreaInsets.top > 0
        }
        return false
    }

    static func centerX(for screen: NSScreen) -> CGFloat {
        screen.frame.midX
    }

    /// Width of the physical camera notch, measured as the gap between the
    /// auxiliary top-left and top-right screen areas (macOS 12+).
    /// Falls back to 162 pt on displays without a notch or older OS.
    static func notchWidth(for screen: NSScreen) -> CGFloat {
        if #available(macOS 12.0, *) {
            let leftW  = screen.auxiliaryTopLeftArea?.width  ?? 0
            let rightW = screen.auxiliaryTopRightArea?.width ?? 0
            let gap    = screen.frame.width - leftW - rightW
            if gap > 60 && gap < 400 { return gap }  // sanity-clamp
        }
        return hasNotch(on: screen) ? 162 : 0
    }

    /// Height of the physical notch / menu-bar inset, so the overlay can hang
    /// just below it rather than disappearing behind the camera housing.
    static func notchHeight(for screen: NSScreen) -> CGFloat {
        if #available(macOS 12.0, *) {
            let inset = screen.safeAreaInsets.top
            if inset > 0 { return inset }
        }
        return 0
    }

    /// Idle window: covers just the camera-notch footprint plus a short strip below,
    /// so it can catch file drags and HUD content without blocking the menu-bar ears.
    static func collapsedSize(for screen: NSScreen) -> NSSize {
        let notchW = notchWidth(for: screen)
        let width = max(notchW > 0 ? notchW : 200, 180)
        let height = max(notchHeight(for: screen), 32) + 40
        return NSSize(width: width, height: height)
    }

    /// Hovered window: the stacked card (music controls + clipboard) that drops down
    /// below the notch.
    static func expandedSize(for screen: NSScreen) -> NSSize {
        // Constant size across tabs; each pane fills it, so no resizing on tab switch.
        let height = max(notchHeight(for: screen), 32) + 280
        return NSSize(width: 410, height: height)
    }

    /// Where a file drag opens the shelf: the open card's own footprint, so the cursor
    /// is already over the drop zone when the card appears, below the menu bar.
    static func dragApproachRect(for screen: NSScreen) -> NSRect {
        let size = expandedSize(for: screen)
        let x = centerX(for: screen) - size.width / 2
        return NSRect(x: x, y: screen.frame.maxY - size.height, width: size.width, height: size.height)
    }

    /// Tight rect hugging just the notch. The card only opens while the cursor is
    /// inside this, so hovering near (but not at) the notch does nothing.
    static func triggerRect(for screen: NSScreen) -> NSRect {
        // Hug the notch footprint itself — no padding — so only a hover genuinely on
        // the notch arms the open. The dwell timer guards against quick sweeps.
        let notchW = notchWidth(for: screen)
        let width = notchW > 0 ? notchW : 180
        let height = max(notchHeight(for: screen), 22)
        let x = centerX(for: screen) - width / 2
        let y = screen.frame.maxY - height
        return NSRect(x: x, y: y, width: width, height: height)
    }
}

// MARK: - Passthrough content view

/// Hosts the overlay's SwiftUI content and, while collapsed, makes the window
/// transparent to clicks so they reach the app below the notch (e.g. browser tabs).
///
/// It returns `nil` from `hitTest(_:)` rather than toggling the window's
/// `ignoresMouseEvents`, because `ignoresMouseEvents` also suppresses drag-and-drop
/// onto the notch. Dragging destinations are resolved by AppKit against registered
/// views directly, bypassing `hitTest`, so drop-to-shelf keeps working here even
/// while every click falls through.
///
/// Pass-through is scoped to everything outside `interactiveRect` — the physical
/// notch footprint (its width, top-aligned to the notch band). Clicks on the notch
/// itself stay live (right-click menu, click-to-expand); clicks in the menu bar
/// beside the notch and in the strip below it — over the browser tabs — fall through.
final class PassthroughContentView: NSView {
    var passesThroughClicks = false
    /// The only region that stays clickable while collapsed, in this view's own
    /// (non-flipped, bottom-left origin) coordinate space. Everything else falls
    /// through. Empty means the whole view falls through.
    var interactiveRect: NSRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard passesThroughClicks else { return super.hitTest(point) }
        // `point` is in the window's base coordinate system; map it into this view.
        let local = convert(point, from: nil)
        return interactiveRect.contains(local) ? super.hitTest(point) : nil
    }
}

// MARK: - Custom NSWindow subclass

final class NotchWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(contentRect: contentRect, styleMask: style, backing: backingStoreType, defer: flag)
        isOpaque = false
        backgroundColor = .clear
        // Kept interactive at the window level; click pass-through while collapsed is
        // handled per-hit by PassthroughContentView so drag-and-drop onto the notch
        // still works (see its note). Toggling ignoresMouseEvents would kill drops.
        ignoresMouseEvents = false
        isMovableByWindowBackground = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hasShadow = false
    }
}
