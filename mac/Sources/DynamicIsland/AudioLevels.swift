import Accelerate
import AppKit
import CoreAudio
import Foundation

/// The sound bars follow what is really playing: from macOS 14.2 the app can listen to the
/// sound going to the speakers through a Core Audio "tap" (permission: "ghi âm thanh hệ thống",
/// asked once). Each 1024-sample block is turned into 7 bands, low notes on the left to high
/// ones on the right. Nothing is kept or sent anywhere — only 7 numbers per frame.
/// Runs only while a song plays; if the permission is refused (the tap hears pure silence) or
/// macOS is older, `live` stays false and the bars keep their animation.
final class AudioLevels: ObservableObject {
    static let shared = AudioLevels()

    /// 0…1 per band, smoothed (fast up, slow down).
    @Published private(set) var levels: [Float] = Array(repeating: 0, count: 7)
    /// Real sound is coming in.
    @Published private(set) var live = false

    private var running = false
    private var impl: AnyObject?
    private var silentSince: Date?
    private var heardAnything = false

    func setPlaying(_ on: Bool) {
        if on == running { return }
        running = on
        if on { start() } else { stop() }
    }

    private func start() {
        guard #available(macOS 14.2, *) else { return }
        let tap = SystemTap { [weak self] bands in self?.receive(bands) }
        if tap.start() { impl = tap } else { impl = nil }
        silentSince = Date()
    }

    private func stop() {
        if #available(macOS 14.2, *) { (impl as? SystemTap)?.stop() }
        impl = nil
        DispatchQueue.main.async {
            self.live = false
            self.levels = Array(repeating: 0, count: 7)
        }
    }

    /// From the audio thread.
    private func receive(_ bands: [Float]) {
        DispatchQueue.main.async {
            guard self.running else { return }
            let loud = bands.contains { $0 > 0.02 }
            if loud { self.heardAnything = true; self.silentSince = nil }
            else if self.silentSince == nil { self.silentSince = Date() }
            // Never anything at all for 4 s while a song plays: permission refused → animation
            let quiet = !self.heardAnything && (self.silentSince.map { Date().timeIntervalSince($0) > 4 } ?? false)
            let isLive = !quiet
            if self.live != isLive { self.live = isLive }
            var next = self.levels
            for i in 0..<7 {
                let v = bands[i]
                next[i] = v > next[i] ? next[i] + (v - next[i]) * 0.6 : next[i] + (v - next[i]) * 0.18
            }
            self.levels = next
        }
    }
}

@available(macOS 14.2, *)
private final class SystemTap {
    private let onBands: ([Float]) -> Void
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "DynamicIsland.audioTap", qos: .userInteractive)
    private let n = 1024
    private var buffer: [Float] = []
    private var fft: vDSP.FFT<DSPSplitComplex>?
    private var window: [Float]

    init(onBands: @escaping ([Float]) -> Void) {
        self.onBands = onBands
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: 1024, isHalfWindow: false)
        fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)
    }

    func start() -> Bool {
        // A tap on everything the Mac plays (mixed to stereo), nobody excluded
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        desc.uuid = UUID()
        desc.muteBehavior = .unmuted
        desc.isPrivate = true
        guard AudioHardwareCreateProcessTap(desc, &tapID) == noErr else { return false }

        // A private aggregate device that carries the tap, so we can read from it
        let dict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "DynamicIsland Tap",
            kAudioAggregateDeviceUIDKey: "DynamicIsland.tap.\(desc.uuid.uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: desc.uuid.uuidString]],
        ]
        guard AudioHardwareCreateAggregateDevice(dict as CFDictionary, &deviceID) == noErr else { stop(); return false }

        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, deviceID, queue) { [weak self] _, input, _, _, _ in
            self?.consume(input)
        }
        guard status == noErr, AudioDeviceStart(deviceID, procID) == noErr else { stop(); return false }
        return true
    }

    func stop() {
        if deviceID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(deviceID, procID)
                AudioDeviceDestroyIOProcID(deviceID, procID)
            }
            AudioHardwareDestroyAggregateDevice(deviceID)
            deviceID = AudioObjectID(kAudioObjectUnknown)
        }
        procID = nil
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    /// Mono-mix the incoming float samples; every full block of 1024 becomes 7 bands.
    private func consume(_ list: UnsafePointer<AudioBufferList>) {
        let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let first = abl.first, let data = first.mData else { return }
        let channels = Int(max(1, first.mNumberChannels))
        let count = Int(first.mDataByteSize) / MemoryLayout<Float>.size / channels
        let samples = data.assumingMemoryBound(to: Float.self)
        for f in 0..<count {
            var s: Float = 0
            for c in 0..<channels { s += samples[f * channels + c] }
            buffer.append(s / Float(channels))
        }
        while buffer.count >= n {
            let block = Array(buffer.prefix(n))
            buffer.removeFirst(n)
            onBands(bands(block))
        }
    }

    private func bands(_ block: [Float]) -> [Float] {
        guard let fft else { return Array(repeating: 0, count: 7) }
        let windowed = vDSP.multiply(block, window)
        var re = [Float](repeating: 0, count: n / 2), im = [Float](repeating: 0, count: n / 2)
        var mags = [Float](repeating: 0, count: n / 2)
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(n / 2))
                    }
                }
                fft.forward(input: split, output: &split)
                vDSP.absolute(split, result: &mags)
            }
        }
        // 7 bands spaced like hearing (≈ 60 Hz … 12 kHz at 48 kHz, 46.9 Hz per bin)
        let edges = [1, 3, 6, 12, 24, 48, 110, 256]
        var out = [Float](repeating: 0, count: 7)
        for b in 0..<7 {
            let slice = mags[edges[b]..<edges[b + 1]]
            let avg = slice.reduce(0, +) / Float(slice.count)
            // to a 0…1 level on a log scale (about 50 dB of range), treble lifted a little
            let db = 20 * log10(max(avg / Float(n), 1e-7)) + Float(b) * 2.5
            out[b] = min(1, max(0, (db + 62) / 50))
        }
        return out
    }
}
