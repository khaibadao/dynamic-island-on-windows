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

    @objc private func quit(_ sender: NSMenuItem) { NSApp.terminate(nil) }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let title = NSMenuItem(title: "Dynamic Island \(version) cho Mac", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        let pin = NSMenuItem(title: "Giữ im Dynamic (bảng không tự đóng)", action: #selector(togglePin(_:)), keyEquivalent: "")
        pin.target = self
        pin.state = model.pinned ? .on : .off
        menu.addItem(pin)

        let login = NSMenuItem(title: "Mở cùng máy", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Thoát", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }
}
