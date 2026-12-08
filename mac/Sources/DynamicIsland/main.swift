import AppKit

// A menu-bar app: no Dock icon, lives in the notch.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
