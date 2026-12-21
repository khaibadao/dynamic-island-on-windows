import AppKit
import SwiftUI
import Combine

/// A small floating card while a tree grows: the tree, the time left and a progress line. Drag it
/// anywhere (the spot is remembered); it fades while the pointer is over it; right-click for a menu.
/// Port of the Windows FocusWidget.
final class FocusWidget {
    private let model: IslandModel
    private let panel: NSPanel
    private var bag = Set<AnyCancellable>()
    private var hiddenUntilDone = false
    let state = WidgetState()

    final class WidgetState: ObservableObject {
        @Published var nudge: String?
        @Published var hover = false
        @Published var dragging = false
    }

    // ── Dragging it (SwiftUI keeps the mouse, so isMovableByWindowBackground alone never moved it) ──
    private var dragFrom: (mouse: CGPoint, origin: CGPoint)?
    private var hoverTimer: Timer?
    func dragMoved() {
        let m = NSEvent.mouseLocation
        guard let from = dragFrom else {
            dragFrom = (m, panel.frame.origin)
            state.dragging = true
            return
        }
        panel.setFrameOrigin(CGPoint(x: from.origin.x + m.x - from.mouse.x, y: from.origin.y + m.y - from.mouse.y))
    }
    func dragEnded() {
        dragFrom = nil
        state.dragging = false
        let o = panel.frame.origin
        Store.shared.change { $0.focusWidgetX = o.x; $0.focusWidgetY = o.y }
    }

    init(model: IslandModel) {
        self.model = model
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 250, height: 84), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = true
        let host = FirstClickHostingView(rootView: FocusCard(widget: self).environmentObject(model).environmentObject(state))
        host.frame = panel.contentView!.bounds
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            guard let self, self.panel.isVisible else { return }
            let o = self.panel.frame.origin
            Store.shared.change { $0.focusWidgetX = o.x; $0.focusWidgetY = o.y }
        }
        model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in DispatchQueue.main.async { self?.sync() } }.store(in: &bag)
        sync()
    }

    private func sync() {
        if !model.focus.running { hiddenUntilDone = false }
        let show = model.focus.running && !hiddenUntilDone
        if show && !panel.isVisible {
            // the app is almost never in front, where SwiftUI's hover doesn't fire: watch the pointer
            hoverTimer?.invalidate()
            hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                guard let self else { return }
                let over = self.panel.frame.insetBy(dx: 8, dy: 8).contains(NSEvent.mouseLocation)
                if over != self.state.hover { self.state.hover = over }
            }
            place()
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.25; panel.animator().alphaValue = 1 }
        } else if !show && panel.isVisible {
            hoverTimer?.invalidate(); hoverTimer = nil
            state.hover = false
            panel.orderOut(nil)
        }
    }

    /// Where you last dragged it; the first time, the bottom-right corner.
    func place(reset: Bool = false) {
        if reset { Store.shared.change { $0.focusWidgetX = nil; $0.focusWidgetY = nil } }
        let area = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        var o = CGPoint(x: area.maxX - panel.frame.width - 4, y: area.minY + 4)
        if let x = Store.shared.s.focusWidgetX, let y = Store.shared.s.focusWidgetY { o = CGPoint(x: x, y: y) }
        // never lost off-screen
        let all = NSScreen.screens.reduce(CGRect.null) { $0.union($1.visibleFrame) }
        o.x = min(max(o.x, all.minX - 14), all.maxX - panel.frame.width + 14)
        o.y = min(max(o.y, all.minY - 14), all.maxY - panel.frame.height + 14)
        panel.setFrameOrigin(o)
    }

    func hideUntilDone() { hiddenUntilDone = true; sync() }

    /// Deep focus: something distracting is open — say so for a few seconds.
    func nudge(_ what: String) {
        guard panel.isVisible else { return }
        state.nudge = what
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in if self?.state.nudge == what { self?.state.nudge = nil } }
    }
}

private struct FocusCard: View {
    let widget: FocusWidget
    @EnvironmentObject var model: IslandModel
    @EnvironmentObject var state: FocusWidget.WidgetState

    var body: some View {
        let f = model.focus
        let left = f.remaining
        ZStack(alignment: .bottom) {
            HStack(spacing: 10) {
                TreeView(kind: f.currentKind, growth: f.progress, size: 34)
                    .frame(width: 40, height: 40).background(Circle().fill(Theme.rgb(0x1A, 0x30, 0x22))).clipShape(Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(left >= 3600 ? String(format: "%d:%02d:%02d", Int(left) / 3600, Int(left) / 60 % 60, Int(left) % 60)
                                      : String(format: "%d:%02d", Int(left) / 60, Int(left) % 60))
                        .font(.system(size: 22, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    Text(state.nudge.map { "👀 \($0) đang mở · quay lại học nhé!" }
                         ?? "\(f.currentKind.name) · đã học \(Int((Double(f.minutes * 60) - left) / 60)) / \(f.minutes) phút")
                        .font(.system(size: 11)).foregroundStyle(state.nudge != nil ? Color(hex: "#FFC05A") : Color.w(0xAA)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 12).padding(.trailing, 16).padding(.top, 8).padding(.bottom, 10)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.w(0x30))
                    Capsule().fill(Theme.focus).frame(width: g.size.width * f.progress)
                }
            }
            .frame(height: 3).padding(.horizontal, 14).padding(.bottom, 5)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: "#EE1C1C1F")))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(state.nudge != nil ? Color(hex: "#CCFF9F0A") : Color(hex: "#7734C759"), lineWidth: 1))
        .shadow(color: Theme.focus.opacity(0.25), radius: 7)
        // pointer on it: almost gone, so what's under it can be read (clear again while dragging)
        .opacity(state.dragging ? 0.9 : state.hover ? 0.12 : 1)
        .animation(.easeOut(duration: 0.18), value: state.hover)
        .animation(.easeOut(duration: 0.12), value: state.dragging)
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { _ in widget.dragMoved() }
            .onEnded { _ in widget.dragEnded() })
        .padding(8)
        .help("Kéo để di chuyển · chuột phải để xem thêm")
        .contextMenu {
            Button("Về góc dưới bên phải") { widget.place(reset: true) }
            Button("Ẩn đến khi trồng xong") { widget.hideUntilDone() }
            Divider()
            Menu("Bỏ cuộc (cây sẽ chết)") { Button("Chắc chắn, bỏ cuộc") { model.focus.giveUp() } }
        }
    }
}
