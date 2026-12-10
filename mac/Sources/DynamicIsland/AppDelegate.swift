import AppKit
import ServiceManagement

/// Starts everything, and keeps a small menu in the menu bar (start at login, quit).
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = IslandModel()
    private var notch: NotchController?
    private var statusItem: NSStatusItem?

    func applicationWillTerminate(_ notification: Notification) {
        model.music.stop()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `DynamicIsland --snapshot <folder>`: draw the island in its states to PNGs, then quit
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            Store.inMemory = true
            let dir = URL(fileURLWithPath: CommandLine.arguments[i + 1])
            let only = i + 2 < CommandLine.arguments.count ? CommandLine.arguments[i + 2] : nil
            MainActor.assumeIsolated { Snapshot.render(to: dir, only: only) }
            exit(0)
        }
        notch = NotchController(model: model)
        model.start()
        model.focusWidget = FocusWidget(model: model)
        makeStatusItem()
        Updater.shared.start()

        // First run: start with the Mac from now on (it can be switched off in the menu)
        if !UserDefaults.standard.bool(forKey: "loginConfigured") {
            UserDefaults.standard.set(true, forKey: "loginConfigured")
            try? SMAppService.mainApp.register()
            model.alert(title: "Dynamic Island đã sẵn sàng", subtitle: "Đưa chuột lên tai thỏ để mở", symbol: "sparkles")
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.notch?.place() }
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Dynamic Island")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    @objc private func toggleLogin(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            model.alert(title: "Không đổi được", subtitle: "Mở System Settings → General → Login Items", symbol: "exclamationmark.triangle")
        }
    }

    @objc private func togglePin(_ sender: NSMenuItem) { model.pinned.toggle(); if model.pinned { model.expanded = true } }

    @objc private func toggleMusic(_ sender: NSMenuItem) {
        Store.shared.change { $0.musicEnabled.toggle() }
        model.music.setEnabled(Store.shared.s.musicEnabled)
    }
    @objc private func toggleCat(_ sender: NSMenuItem) { Store.shared.change { $0.showCat.toggle() }; model.endWalk() }
    @objc private func toggleWalk(_ sender: NSMenuItem) { Store.shared.change { $0.mayWalks.toggle() }; model.endWalk() }
    @objc private func toggleFullscreen(_ sender: NSMenuItem) { Store.shared.change { $0.hideInFullscreen.toggle() } }
    @objc private func toggleDnd(_ sender: NSMenuItem) { model.toggleDnd() }
    @objc private func setAmbient(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? String else { return }
        Store.shared.change { $0.ambient = mode }
        model.objectWillChange.send()
    }
    @objc private func openSettings(_ sender: NSMenuItem) { SettingsWindow.shared.show() }
    @objc private func checkUpdate(_ sender: NSMenuItem) {
        Updater.shared.check(manual: true) { [weak self] text in
            self?.model.alert(title: "Kiểm tra cập nhật", subtitle: text, symbol: "arrow.down.circle", bypassDnd: true)
        }
    }

    @objc private func quit(_ sender: NSMenuItem) { NSApp.terminate(nil) }
}

extension AppDelegate: NSMenuDelegate {
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, on: Bool? = nil, enabled: Bool = true, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let on { item.state = on ? .on : .off }
        item.isEnabled = enabled && action != nil
        menu.addItem(item)
        return item
    }

    /// The same items as the Windows tray menu (minus what a Mac can't do: notification banners).
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let s = Store.shared.s
        let title = add(menu, "Dynamic Island \(Updater.current) cho Mac", nil)
        title.attributedTitle = NSAttributedString(string: title.title, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)])
        menu.addItem(.separator())

        _ = add(menu, s.musicEnabled ? "Nhạc: Bật" : "Nhạc: Tắt", #selector(toggleMusic(_:)), on: s.musicEnabled)
        _ = add(menu, "Mở cùng máy", #selector(toggleLogin(_:)), on: SMAppService.mainApp.status == .enabled)
        _ = add(menu, "Giữ im Dynamic (bảng không tự đóng)", #selector(togglePin(_:)), on: model.pinned)
        _ = add(menu, "Không làm phiền", #selector(toggleDnd(_:)), on: s.doNotDisturb)
        _ = add(menu, "Hiện mèo", #selector(toggleCat(_:)), on: s.showCat)
        _ = add(menu, "Mèo đi dạo", #selector(toggleWalk(_:)), on: s.mayWalks, enabled: s.showCat)
        _ = add(menu, "Ẩn khi toàn màn hình", #selector(toggleFullscreen(_:)), on: s.hideInFullscreen)

        let ambient = NSMenuItem(title: "Loang màu", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        if model.inCall {
            let why = NSMenuItem(title: "Đang giảm: đang gọi video", action: nil, keyEquivalent: "")
            why.isEnabled = false
            sub.addItem(why)
        } else if s.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let why = NSMenuItem(title: "Đang giảm: macOS đang giảm chuyển động", action: nil, keyEquivalent: "")
            why.isEnabled = false
            sub.addItem(why)
        }
        for (mode, name) in [("full", "Đầy đủ (nốt nhạc trôi)"), ("light", "Nhẹ (đứng yên, không trôi)"), ("off", "Tắt")] {
            let item = NSMenuItem(title: name, action: #selector(setAmbient(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
            item.state = s.ambient == mode ? .on : .off
            sub.addItem(item)
        }
        ambient.submenu = sub
        menu.addItem(ambient)

        menu.addItem(.separator())
        _ = add(menu, "Cài đặt & quyền riêng tư…", #selector(openSettings(_:)), key: ",")
        _ = add(menu, "Kiểm tra cập nhật", #selector(checkUpdate(_:)))
        menu.addItem(.separator())
        _ = add(menu, "Thoát", #selector(quit(_:)), key: "q")
    }
}
