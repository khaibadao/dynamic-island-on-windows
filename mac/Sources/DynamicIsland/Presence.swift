import AppKit
import CoreMediaIO

/// What's going on on the screen, checked every 2 s (Windows: the fullscreen / presenting /
/// in-call checks in NotchWindow):
/// - an app is full screen on the notch's display (video, a game, Keynote presenting) → the island hides;
/// - the camera is on (a video call) → Mây and the eyes keep still and the effects get lighter.
final class Presence {
    var onChange: ((_ fullscreen: Bool, _ camera: Bool) -> Void)?
    private var timer: Timer?
    private(set) var fullscreen = false
    private(set) var camera = false

    func start(screen: @escaping () -> NSScreen) {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let s = screen()
            let fs = Self.fullscreen(on: s)
            DispatchQueue.global(qos: .utility).async {
                let cam = Self.cameraInUse()
                DispatchQueue.main.async {
                    if fs != self.fullscreen || cam != self.camera {
                        self.fullscreen = fs
                        self.camera = cam
                        self.onChange?(fs, cam)
                    }
                }
            }
        }
    }

    /// The front app has a normal window covering the whole display (menu bar hidden).
    static func fullscreen(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid(),
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        // Quartz coordinates: top-left of the main display is 0,0
        let main = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let f = screen.frame
        let target = CGRect(x: f.minX, y: main - f.maxY, width: f.width, height: f.height)
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? Int32) == front.processIdentifier,
                  (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  let bounds = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
            if abs(bounds.minX - target.minX) < 1 && abs(bounds.minY - target.minY) < 1
                && abs(bounds.width - target.width) < 1 && abs(bounds.height - target.height) < 1 { return true }
        }
        return false
    }

    /// Any camera in use by any app (the green light), read from CoreMediaIO — the camera itself is never opened.
    static func cameraInUse() -> Bool {
        var addr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                             mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                             mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == 0, size > 0 else { return false }
        let count = Int(size) / MemoryLayout<CMIOObjectID>.size
        var devices = [CMIOObjectID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &devices) == 0 else { return false }
        for d in devices {
            var running: UInt32 = 0
            var rAddr = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                  mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
            var got: UInt32 = 0
            if CMIOObjectGetPropertyData(d, &rAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &running) == 0, running != 0 { return true }
        }
        return false
    }
}
