import AppKit
import IOKit.ps

/// Battery, sound and the quick buttons' actions (microphone, screenshot, lock).
enum SystemInfo {
    /// Battery percent and whether it's charging; nil on a Mac without a battery.
    static func battery() -> (percent: Int, charging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let cap = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let charging = (d[kIOPSIsChargingKey] as? Bool) == true || (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            return (cap * 100 / max, charging)
        }
        return nil
    }

    @discardableResult
    static func script(_ source: String) -> String? {
        var error: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&error).stringValue
    }

    /// System output volume 0…100.
    static func volume() -> Int { Int(script("output volume of (get volume settings)") ?? "") ?? 50 }
    static func setVolume(_ v: Int) { script("set volume output volume \(max(0, min(100, v)))") }

    static func micMuted() -> Bool { (Int(script("input volume of (get volume settings)") ?? "") ?? 50) == 0 }
    /// Mutes the microphone (input volume 0) or brings it back to where it was.
    static func toggleMic() -> Bool {
        if micMuted() {
            let back = UserDefaults.standard.integer(forKey: "micVolume")
            script("set volume input volume \(back > 0 ? back : 70)")
            return false
        }
        UserDefaults.standard.set(Int(script("input volume of (get volume settings)") ?? "") ?? 70, forKey: "micVolume")
        script("set volume input volume 0")
        return true
    }

    /// Pick an area; the picture goes to the clipboard (and so into Copy).
    static func screenshot() { run("/usr/sbin/screencapture", ["-i", "-c"]) }

    /// Locks the Mac (the lock screen, like ⌃⌘Q); if that isn't available, turns the screen off.
    static func lock() {
        typealias LockFn = @convention(c) () -> Void
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            unsafeBitCast(sym, to: LockFn.self)()
            return
        }
        run("/usr/bin/pmset", ["displaysleepnow"])
    }

    private static func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }
}
