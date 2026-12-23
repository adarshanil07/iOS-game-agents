// Owner: platform-ui-engineer. T-140b. Pure mixing maths and clip loading for the T-140 audio clips. No AVAudioEngine here.
import AVFoundation
import Foundation
import WorldAssets

/// Pure functions: speed, rpm and slip in, gains and rates out. Unit tested without any audio engine.
enum FeelClipMix {
    /// Engine band centres in rpm, low to high (idle, low, mid, high). Overridden by audio_manifest.json when present.
    static let defaultBandRpm: [Double] = [900, 2200, 3800, 5600]
    static let pitchRange = 0.15
    static let trafficBedGain: Float = 0.12
    static let maxSkidGain: Float = 0.6
    static let maxWindGain: Float = 0.5

    /// Speed fraction 0...1 mapped across the band range (no gearbox: rpm simply spans idle to the top band).
    static func rpm(speedFraction: Double, bands: [Double] = defaultBandRpm) -> Double {
        guard let lo = bands.first, let hi = bands.last else { return 0 }
        return lo + (hi - lo) * min(max(speedFraction, 0), 1)
    }

    /// Equal-power crossfade weights, one per band: only the two bands around `rpm` are audible and the
    /// squares sum to 1, so the loudness stays steady through the sweep.
    static func bandWeights(rpm: Double, bands: [Double] = defaultBandRpm) -> [Float] {
        guard bands.count > 1 else { return bands.map { _ in 1 } }
        var weights = [Float](repeating: 0, count: bands.count)
        if rpm <= bands[0] { weights[0] = 1; return weights }
        if rpm >= bands[bands.count - 1] { weights[bands.count - 1] = 1; return weights }
        for i in 0..<(bands.count - 1) where rpm >= bands[i] && rpm <= bands[i + 1] {
            let t = (rpm - bands[i]) / (bands[i + 1] - bands[i])
            weights[i] = Float(cos(t * .pi / 2))
            weights[i + 1] = Float(sin(t * .pi / 2))
            break
        }
        return weights
    }

    /// Playback rate per band: the band's loop is shifted towards the real rpm, limited to +-15%.
    static func bandRates(rpm: Double, bands: [Double] = defaultBandRpm) -> [Float] {
        bands.map { centre in
            guard centre > 0 else { return 1 }
            return Float(min(max(rpm / centre, 1 - pitchRange), 1 + pitchRange))
        }
    }

    /// Skid squeal from rear slip (0 = gripping, 1 = fully sliding): silent below 0.15, full by 0.6, smooth between.
    static func skidGain(slip: Double) -> Float {
        let t = min(max((slip - 0.15) / 0.45, 0), 1)
        return maxSkidGain * Float(t * t * (3 - 2 * t))
    }

    /// Road and wind rush from speed: a quiet floor while moving, rising with speed squared.
    static func windGain(speedFraction: Double) -> Float {
        let s = min(max(speedFraction, 0), 1)
        return s <= 0 ? 0 : maxWindGain * Float(0.1 + 0.9 * s * s)
    }
}

/// The decoded clips. Each is optional so a missing or unreadable file only loses that layer.
struct FeelClipLibrary: @unchecked Sendable {   // buffers are immutable after load and only read by the audio queue
    var engineBands: [AVAudioPCMBuffer?]   // idle, low, mid, high
    var bandRpm: [Double]
    var skid: AVAudioPCMBuffer?
    var wind: AVAudioPCMBuffer?
    var trafficBed: AVAudioPCMBuffer?

    /// The clip engine needs all four bands; with any missing the placeholder synth engine is used instead.
    var usesClipEngine: Bool { engineBands.count == 4 && engineBands.allSatisfy { $0 != nil } }

    static let engineFiles = ["wz_engine_idle", "wz_engine_low", "wz_engine_mid", "wz_engine_high"]

    /// `loader` maps a clip name (no extension) to a buffer, nil when absent. Tests pass their own.
    static func load(bandRpm: [Double] = FeelClipMix.defaultBandRpm,
                     loader: (String) -> AVAudioPCMBuffer? = { FeelClipLibrary.bundleBuffer($0) }) -> FeelClipLibrary {
        FeelClipLibrary(engineBands: engineFiles.map(loader), bandRpm: bandRpm,
                        skid: loader("wz_tyre_skid"), wind: loader("wz_wind_road"), trafficBed: loader("wz_traffic_bed"))
    }

    /// Reads engine band centres from audio_manifest.json; falls back to the defaults on any problem.
    static func manifestBandRpm(in bundle: Bundle = WorldAssets.bundle) -> [Double] {
        struct Manifest: Decodable { struct Clip: Decodable { var id: String; var rpm: Double? }; var clips: [Clip] }
        guard let url = bundle.url(forResource: "audio_manifest", withExtension: "json")
                ?? bundle.url(forResource: "audio_manifest", withExtension: "json", subdirectory: "Audio"),
              let data = try? Data(contentsOf: url), let manifest = try? JSONDecoder().decode(Manifest.self, from: data)
        else { return FeelClipMix.defaultBandRpm }
        let rpms = ["engine_idle", "engine_low", "engine_mid", "engine_high"].compactMap { id in
            manifest.clips.first { $0.id == id }?.rpm
        }
        return rpms.count == 4 && rpms == rpms.sorted() ? rpms : FeelClipMix.defaultBandRpm
    }

    static func bundleBuffer(_ name: String) -> AVAudioPCMBuffer? {
        let bundle = WorldAssets.bundle
        guard let url = bundle.url(forResource: name, withExtension: "caf")
                ?? bundle.url(forResource: name, withExtension: "caf", subdirectory: "Audio"),
              let file = try? AVAudioFile(forReading: url), file.length > 0, file.length < 10_000_000,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { return nil }
        do { try file.read(into: buffer) } catch { return nil }
        return buffer
    }
}
