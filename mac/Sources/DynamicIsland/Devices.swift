import Foundation
import IOKit.ps

/// Battery of connected Bluetooth headphones (AirPods and others), as macOS reports it, and the
/// Mac's own battery: plugged in / out, 20% and 10% warnings. Windows: BluetoothBatteryWatcher, BatteryWatcher.
final class DeviceWatcher {
    struct Headset: Equatable { let name: String; let percent: Int; let parts: Int }

    private(set) var headsets: [Headset] = []
    var onHeadsets: (([Headset]) -> Void)?
    /// A headset connected (or ran low).
    var onConnected: ((Headset, Bool) -> Void)?
    /// Charger plugged in (true) or out, with the battery percent.
    var onPlugged: ((Int, Bool) -> Void)?
    /// Battery down to 20% or 10%: percent, and time left if known.
    var onLow: ((Int, String) -> Void)?

    private var timer: Timer?
    private var charging: Bool?
    private var lowestWarned = 101
    private var lowHeadsetWarned = Set<String>()
    private var tick = 0

    func start() {
        charging = SystemInfo.battery()?.charging
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.check() }
        pollHeadsets()
    }

    private func check() {
        if let b = SystemInfo.battery() {
            if let was = charging, was != b.charging {
                if b.charging { lowestWarned = 101 }
                onPlugged?(b.percent, b.charging)
            }
            charging = b.charging
            if !b.charging {
                for level in [20, 10] where b.percent <= level && level < lowestWarned {
                    lowestWarned = level
                    onLow?(b.percent, Self.remaining())
                    break
                }
            }
        }
        tick += 1
        if tick % 15 == 0 { pollHeadsets() }     // every 30 s
    }

    /// " · còn khoảng 2 giờ 15 phút" while on battery, if macOS knows.
    static func remaining() -> String {
        let t = IOPSGetTimeRemainingEstimate()
        if t <= 0 || t > 86400 { return "" }
        let h = Int(t / 3600), m = Int(t / 60) % 60
        return h >= 1 ? " · còn khoảng \(h) giờ \(m) phút" : " · còn khoảng \(m) phút"
    }

    /// system_profiler knows the battery of connected AirPods / Beats and many other headsets.
    private func pollHeadsets() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            p.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let found = Self.parse(data)
            DispatchQueue.main.async { self?.update(found) }
        }
    }

    static func parse(_ data: Data) -> [Headset] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var out: [Headset] = []
        for ctrl in list {
            for group in (ctrl["device_connected"] as? [[String: Any]]) ?? [] {
                for (name, v) in group {
                    guard let info = v as? [String: Any] else { continue }
                    func pct(_ k: String) -> Int? { (info[k] as? String).flatMap { Int($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) } }
                    let parts = [pct("device_batteryLevelLeft"), pct("device_batteryLevelRight")].compactMap { $0 }
                    let main = pct("device_batteryLevelMain") ?? pct("device_batteryLevel")
                    guard let level = parts.min() ?? main else { continue }
                    out.append(Headset(name: name, percent: level, parts: parts.count))
                }
            }
        }
        return out
    }

    private func update(_ found: [Headset]) {
        let before = Set(headsets.map(\.name))
        for h in found where !before.contains(h.name) { onConnected?(h, h.percent <= 20) }
        for h in found where h.percent <= 20 && before.contains(h.name) && !lowHeadsetWarned.contains(h.name) {
            lowHeadsetWarned.insert(h.name); onConnected?(h, true)
        }
        for h in found where h.percent > 25 { lowHeadsetWarned.remove(h.name) }
        if found != headsets { headsets = found; onHeadsets?(found) }
    }
}
