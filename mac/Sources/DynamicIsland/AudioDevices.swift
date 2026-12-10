import CoreAudio
import AudioToolbox
import Foundation

/// The speakers / headphones the Mac can play through, switching between them (like choosing one
/// in Control Centre), and the system volume as it changes (for the notch's own volume bar).
/// Windows: AudioOutputs + VolumeWatcher.
enum AudioDevices {
    struct Device: Equatable { let id: AudioDeviceID; let name: String; let isBluetooth: Bool }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    static var defaultOutput: AudioDeviceID {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }

    /// Devices that can play sound, in the system's order.
    static func outputs() -> [Device] {
        var a = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size)
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids)
        return ids.compactMap { id in
            var sa = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
            var ss: UInt32 = 0
            AudioObjectGetPropertyDataSize(id, &sa, 0, nil, &ss)
            guard ss > 0 else { return nil }
            var na = address(kAudioObjectPropertyName)
            var name: CFString = "" as CFString
            var ns = UInt32(MemoryLayout<CFString>.size)
            _ = withUnsafeMutablePointer(to: &name) { AudioObjectGetPropertyData(id, &na, 0, nil, &ns, $0) }
            var ta = address(kAudioDevicePropertyTransportType)
            var transport: UInt32 = 0, ts = UInt32(MemoryLayout<UInt32>.size)
            AudioObjectGetPropertyData(id, &ta, 0, nil, &ts, &transport)
            // virtual / aggregate devices (Zoom, Teams) aren't speakers
            if transport == kAudioDeviceTransportTypeAggregate || transport == kAudioDeviceTransportTypeVirtual { return nil }
            return Device(id: id, name: name as String, isBluetooth: transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE)
        }
    }

    static func setDefaultOutput(_ id: AudioDeviceID) {
        var dev = id
        var a = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
        var s = address(kAudioHardwarePropertyDefaultSystemOutputDevice)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &s, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &dev)
    }

    /// One click: the next speakers / headphones. The name of the new one.
    static func next() -> String? {
        let list = outputs()
        guard list.count > 1 else { return list.first?.name }
        let i = list.firstIndex { $0.id == defaultOutput } ?? -1
        let n = list[(i + 1) % list.count]
        setDefaultOutput(n.id)
        return n.name
    }

    static var currentName: String { outputs().first { $0.id == defaultOutput }?.name ?? "Loa" }

    /// Volume 0…1 and muted, of the default output.
    static func volume() -> (Float, Bool) {
        let id = defaultOutput
        var v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        var a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        if AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) != noErr {
            a = address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 1)
            AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v)
        }
        var m = UInt32(0), ms = UInt32(MemoryLayout<UInt32>.size)
        var ma = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        AudioObjectGetPropertyData(id, &ma, 0, nil, &ms, &m)
        return (v, m != 0)
    }

    // ── Listening for changes ──
    private static var onChange: ((Float, Bool) -> Void)?
    private static var watched: AudioDeviceID = 0
    private static let queue = DispatchQueue(label: "audio.watch")

    /// Calls back (on the main thread) whenever the volume or mute changes, following the default device.
    static func watch(_ callback: @escaping (Float, Bool) -> Void) {
        onChange = callback
        var def = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &def, queue) { _, _ in rewatch() }
        rewatch()
    }

    private static func rewatch() {
        let id = defaultOutput
        guard id != watched else { return }
        watched = id
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            let (v, m) = volume()
            DispatchQueue.main.async { onChange?(v, m) }
        }
        for sel in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            var a = address(sel, kAudioDevicePropertyScopeOutput)
            AudioObjectAddPropertyListenerBlock(id, &a, queue, block)
        }
        var ch = address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 1)
        AudioObjectAddPropertyListenerBlock(id, &ch, queue, block)
    }
}
