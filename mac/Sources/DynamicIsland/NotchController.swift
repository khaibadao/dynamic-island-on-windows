import AppKit
import SwiftUI
import Combine

/// A borderless panel that never takes focus by itself, on every Space and above full-screen apps.
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }    // so the deadline box can be typed in
    override var canBecomeMain: Bool { false }
}

/// Takes the first click even though the panel is never the active window (without this,
/// macOS spends the first click on bringing the panel forward and the button never sees it).
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Puts the island over the notch (or at the top centre of a screen without one) and
/// opens it when the pointer reaches the notch, closes it when the pointer leaves.
final class NotchController {
    private let model: IslandModel
    private let panel: NotchPanel
    private var timer: Timer?
    private var leftAt: Date?
    private var cancellables = Set<AnyCancellable>()

    /// The window is a fixed size; the island draws itself inside it at its current size.
    static let windowSize = CGSize(width: 980, height: 460)

    init(model: IslandModel) {
        self.model = model
        panel = NotchPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .mainMenu + 3
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.becomesKeyOnlyIfNeeded = true     // takes the keyboard only for a text box
        panel.acceptsMouseMovedEvents = true

        let host = FirstClickHostingView(rootView: IslandView().environmentObject(model))
        host.frame = NSRect(origin: .zero, size: Self.windowSize)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        place()
        panel.orderFrontRegardless()

        // Clicks go through to the menu bar unless the island is open
        model.$expanded.sink { [weak self] open in
            DispatchQueue.main.async {
                self?.panel.ignoresMouseEvents = !open
                if !open { self?.panel.resignKey() }
            }
        }.store(in: &cancellables)
        // Opened while a message shows: go to where it belongs (Windows: a click on the message)
        model.$expanded.removeDuplicates().filter { $0 }.sink { [weak model] _ in
            if let tab = model?.alert?.tab { model?.tab = tab }
            if model?.alert != nil { model?.dismissAlert() }
        }.store(in: &cancellables)
        // ⌃⌥N: the panel takes the keyboard so the box can be typed in right away
        model.$quickNoteRequest.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.panel.ignoresMouseEvents = false
                self?.panel.makeKeyAndOrderFront(nil)
            }
        }.store(in: &cancellables)

        // Full screen (a video, a game, Keynote) → step aside; camera on → a video call
        presence.onChange = { [weak self] fs, cam in
            guard let self else { return }
            self.model.inCall = cam && Store.shared.s.lightDuringCalls
            self.applyVisibility()
        }
        presence.start { [weak self] in self?.screen ?? NSScreen.main! }
        Store.shared.$s.map(\.hideFromScreenShare).removeDuplicates().sink { [weak self] hide in
            self?.panel.sharingType = hide ? .none : .readOnly
        }.store(in: &cancellables)
        Store.shared.$s.map(\.hideInFullscreen).removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.applyVisibility() }
        }.store(in: &cancellables)

        // 20 times a second is plenty to notice the pointer, and costs nothing
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.watchPointer() }

        // Two-finger sideways swipe on the open panel → previous / next tab, one per gesture
        // (Windows: WM_MOUSEHWHEEL). A row that scrolls sideways itself keeps its scroll.
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            if let self, !self.model.expanded, self.hoverAlert, self.model.alert != nil, e.window === self.panel {
                return self.swipeOnAlert(e)
            }
            guard let self, self.model.expanded, e.window === self.panel, !self.model.sidewaysScrollHere else { return e }
            if e.phase == .began || e.phase == .mayBegin { self.sideways = 0 }
            guard abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) * 1.5 else { return e }
            if Date().timeIntervalSince(self.lastSwipe) < 0.45 { return nil }
            self.sideways += e.scrollingDeltaX
            if abs(self.sideways) >= (e.hasPreciseScrollingDeltas ? 60 : 3) {
                // Fingers moving left (content to the left) = next tab, as on Windows
                self.model.stepTab(self.sideways < 0 ? 1 : -1)
                self.sideways = 0
                self.lastSwipe = Date()
            }
            return nil
        }
    }
    private let presence = Presence()
    private var hidden = false
    private var faded = false

    /// Nearly see-through while the pointer is over the closed pill but not at the top edge.
    private func setFaded(_ on: Bool) {
        if on == faded { return }
        faded = on
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = on ? 0.15 : 0.25
            panel.animator().alphaValue = hidden ? 0 : on ? 0.15 : 1
        }
    }

    /// Hidden while something is full screen (if that's switched on), never while it's open.
    private func applyVisibility() {
        let hide = presence.fullscreen && Store.shared.s.hideInFullscreen && !model.expanded && !model.pinned
        if hide == hidden { return }
        hidden = hide
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            panel.animator().alphaValue = hide ? 0 : faded ? 0.15 : 1
        }
    }

    private var sideways: CGFloat = 0
    private var lastSwipe = Date.distantPast

    /// The pointer is on a message while the island is closed.
    private var hoverAlert = false
    private func setHoverAlert(_ on: Bool) {
        if on == hoverAlert { return }
        hoverAlert = on
        model.holdAlert(on)
        // Closed, clicks and scrolls normally go through; over a message the panel takes them
        if !model.expanded { panel.ignoresMouseEvents = !on }
        // pointer left mid-swipe: settle where it is
        if !on, model.alertDrag > 0, model.alert != nil { model.endAlertDrag(flick: false) }
    }

    /// Two fingers over a closed message: it follows them to the right; lifted far enough, it goes.
    private func swipeOnAlert(_ e: NSEvent) -> NSEvent? {
        // momentum after the fingers lift is ignored (the lift already decided)
        if e.momentumPhase != [] { return nil }
        // with natural scrolling the delta already follows the fingers
        let dx: CGFloat = e.isDirectionInvertedFromDevice ? e.scrollingDeltaX : -e.scrollingDeltaX
        if !e.hasPreciseScrollingDeltas {
            // a mouse with a sideways wheel: one notch to the right is enough
            if dx > 0 && abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) { model.swipeAlertAway() }
            return nil
        }
        switch e.phase {
        case .began, .mayBegin:
            lastDX = 0
        case .changed:
            if abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) || model.alertDrag > 0 {
                model.dragAlert(by: dx)
                lastDX = dx
            }
        case .ended, .cancelled:
            model.endAlertDrag(flick: lastDX > 10)
            lastDX = 0
        default:
            break
        }
        return nil
    }
    private var lastDX: CGFloat = 0

    /// The screen with a notch (built-in display), else the main one.
    private var screen: NSScreen {
        NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? NSScreen.screens[0]
    }

    func place() {
        let s = screen
        // The notch's size: what's between the two menu-bar areas beside it
        if let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea, s.safeAreaInsets.top > 0 {
            model.notchSize = CGSize(width: s.frame.width - left.width - right.width, height: s.safeAreaInsets.top)
            model.hasNotch = true
        } else {
            model.notchSize = CGSize(width: 200, height: max(24, s.frame.maxY - s.visibleFrame.maxY))
            model.hasNotch = false
        }
        let size = Self.windowSize
        panel.setFrame(NSRect(x: s.frame.midX - size.width / 2, y: s.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func watchPointer() {
        let p = NSEvent.mouseLocation
        let s = screen
        let top = s.frame.maxY
        let cx = s.frame.midX

        if hidden { return }
        if !model.expanded {
            // As on Windows: only the very top edge (the last 3 pt, where the pointer stops)
            // opens the island. Over the rest of the pill it just fades away so what's under
            // it can be seen and clicked (clicks go through while it's closed).
            let w = model.collapsedWidth + 16
            let h = model.pillHeight + 6
            let overPill = abs(p.x - cx) <= w / 2 && p.y >= top - h && p.y <= top + 1
            let atEdge = abs(p.x - cx) <= w / 2 && p.y >= top - 3
            if atEdge { setHoverAlert(false); setFaded(false); model.expanded = true; leftAt = nil; return }
            // Over a message: it stays clear (no fade), waits, and takes swipes and clicks
            let ah: CGFloat = model.pillHeight + 6 + IslandModel.alertBubbleHeight + 4
            let aw: CGFloat = max(w, model.alertBubbleWidth + 8)
            let overAlert = model.alert != nil && abs(p.x - cx) <= aw / 2 && p.y >= top - ah && p.y <= top + 1
            setHoverAlert(overAlert)
            setFaded(overPill && !overAlert)
            return
        }
        setHoverAlert(false)

        // Open: stays while the pointer is over it, pinned, or something is being typed
        let size = model.expandedSize
        let over = abs(p.x - cx) <= size.width / 2 + 12 && p.y >= top - size.height - 12 && p.y <= top + 1
        // a copied text or picture being dragged out keeps it open until it's dropped
        if model.draggingOut && NSEvent.pressedMouseButtons & 1 == 0 { model.draggingOut = false }
        if over || model.pinned || model.typing || model.draggingOut { leftAt = nil; return }
        if leftAt == nil { leftAt = Date() }
        // like Windows (250 ms): gone soon after the pointer leaves
        if let t = leftAt, Date().timeIntervalSince(t) > 0.2 {
            model.expanded = false
            leftAt = nil
        }
    }
}
