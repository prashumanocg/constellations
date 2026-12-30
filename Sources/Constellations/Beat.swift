import CoreAudio
import Foundation
import os

/// Turns a stream of bass energy readings into 0...1: how much the song just stepped up.
struct DropDetector {
    private var fast = 0.0, slow = 0.0, heard = 0.0

    mutating func feed(energy: Double, seconds: Double) -> Double {
        if energy < 1e-7 { return 0 }  // silence or pause: keep the song's average as it is
        if heard == 0 { slow = energy; fast = energy }
        heard += seconds
        fast += (energy - fast) * min(1, seconds / 0.12)
        slow += (energy - slow) * min(1, seconds / 12)
        if heard < 2 { return 0 }  // not enough of the song to compare against yet
        return min(1, max(0, (sqrt(fast / slow) - 1.15) / 0.6))
    }
}

/// 0...1 on each bass hit, falling away smoothly in between.
struct PulseDetector {
    private var fast = 0.0, slow = 0.0, pulse = 0.0

    mutating func feed(energy: Double, seconds: Double) -> Double {
        fast += (energy - fast) * min(1, seconds / 0.03)
        slow += (energy - slow) * min(1, seconds / 0.5)
        let hit = energy < 1e-7 || slow <= 0 ? 0 : min(1, max(0, (sqrt(fast / slow) - 1.05) / 0.5))
        pulse = max(hit, pulse * exp(-seconds / 0.18))
        return pulse
    }
}

/// Listens to what the Mac is playing through a Core Audio tap. Nothing is stored.
final class BeatListener {
    private let value = OSAllocatedUnfairLock(initialState: (level: 0.0, heard: false, pulse: 0.0))
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "constellation.beat", qos: .userInteractive)

    var level: Double { value.withLock { $0.level } }
    var hasAudio: Bool { value.withLock { $0.heard } }
    var pulse: Double { value.withLock { $0.pulse } }

    /// False when macOS refuses the tap; the app then runs without beat effects.
    func start() -> Bool {
        guard #available(macOS 14.2, *), proc == nil else { return proc != nil }
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return false }

        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format)
        let rate = format.mSampleRate > 0 ? format.mSampleRate : 48_000

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Constellations Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device) == noErr else {
            stop(); return false
        }

        var detector = DropDetector(), beats = PulseDetector(), low: Float = 0
        let smoothing = Float(1 - exp(-2 * Double.pi * 150 / rate))  // ~150 Hz low-pass: kick and bass
        let value = value
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { _, input, _, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            guard let buffer = buffers.first, let data = buffer.mData else { return }
            let samples = data.assumingMemoryBound(to: Float.self)
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            let step = max(1, Int(buffer.mNumberChannels))
            var sum: Float = 0, frames = 0
            for i in stride(from: 0, to: count, by: step) {
                low += smoothing * (samples[i] - low)
                sum += low * low
                frames += 1
            }
            if frames == 0 { return }
            let energy = Double(sum) / Double(frames)
            let level = detector.feed(energy: energy, seconds: Double(frames) / rate)
            let pulse = beats.feed(energy: energy, seconds: Double(frames) / rate)
            value.withLock { $0 = (level, $0.heard || energy > 1e-7, pulse) }
        }
        guard status == noErr, AudioDeviceStart(device, proc) == noErr else { stop(); return false }
        return true
    }

    func stop() {
        if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if #available(macOS 14.2, *), tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
        value.withLock { $0 = (0, false, 0) }
    }

    static func selftest() {
        var d = DropDetector(), steady = 0.0, hit = 0.0
        for _ in 0..<1000 { steady = d.feed(energy: 0.01, seconds: 0.01) }
        precondition(steady == 0)
        for _ in 0..<30 { hit = d.feed(energy: 0.08, seconds: 0.01) }
        precondition(hit == 1)
        precondition(d.feed(energy: 0, seconds: 0.01) == 0)

        var p = PulseDetector(), pulse = 0.0
        for _ in 0..<1000 { pulse = p.feed(energy: 0.01, seconds: 0.01) }
        precondition(pulse < 0.01)
        for _ in 0..<5 { pulse = p.feed(energy: 0.08, seconds: 0.01) }  // a kick
        precondition(pulse == 1)
        for _ in 0..<40 { pulse = p.feed(energy: 0.01, seconds: 0.01) }
        precondition(pulse < 0.2)
    }
}
