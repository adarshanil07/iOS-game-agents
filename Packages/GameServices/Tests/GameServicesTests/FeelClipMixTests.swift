import AVFoundation
import Testing
@testable import GameServices

@Suite("Feel clip mix (T-140b)")
struct FeelClipMixTests {
    let bands = FeelClipMix.defaultBandRpm

    @Test func weightsAreEqualPowerAndOnlyTwoBandsSound() {
        for rpm in stride(from: 0.0, through: 7_000, by: 123) {
            let w = FeelClipMix.bandWeights(rpm: rpm, bands: bands)
            #expect(abs(w.reduce(0) { $0 + $1 * $1 } - 1) < 1e-5)
            #expect(w.filter { $0 > 0.0001 }.count <= 2)
        }
    }

    @Test func weightsHitBandCentresAndClampAtEnds() {
        #expect(FeelClipMix.bandWeights(rpm: 0, bands: bands) == [1, 0, 0, 0])
        #expect(FeelClipMix.bandWeights(rpm: 2_200, bands: bands)[1] > 0.999)
        #expect(FeelClipMix.bandWeights(rpm: 9_999, bands: bands) == [0, 0, 0, 1])
        let mid = FeelClipMix.bandWeights(rpm: 3_000, bands: bands)   // between low (2200) and mid (3800)
        #expect(abs(mid[1] - mid[2]) < 1e-5)
    }

    @Test func ratesStayWithinFifteenPercent() {
        for rpm in [0.0, 900, 1_500, 3_000, 5_600, 9_000] {
            for r in FeelClipMix.bandRates(rpm: rpm, bands: bands) { #expect(r >= 0.85 && r <= 1.15) }
        }
        #expect(FeelClipMix.bandRates(rpm: 2_200, bands: bands)[1] == 1)
    }

    @Test func rpmSpansTheBands() {
        #expect(FeelClipMix.rpm(speedFraction: 0) == 900)
        #expect(FeelClipMix.rpm(speedFraction: 1) == 5_600)
        #expect(FeelClipMix.rpm(speedFraction: 5) == 5_600)
    }

    @Test func skidFollowsSlip() {
        #expect(FeelClipMix.skidGain(slip: 0) == 0)
        #expect(FeelClipMix.skidGain(slip: 0.15) == 0)
        #expect(FeelClipMix.skidGain(slip: 1) == FeelClipMix.maxSkidGain)
        #expect(FeelClipMix.skidGain(slip: 0.3) < FeelClipMix.skidGain(slip: 0.45))
    }

    @Test func windFollowsSpeed() {
        #expect(FeelClipMix.windGain(speedFraction: 0) == 0)
        #expect(FeelClipMix.windGain(speedFraction: 0.2) < FeelClipMix.windGain(speedFraction: 0.8))
        #expect(FeelClipMix.windGain(speedFraction: 1) == FeelClipMix.maxWindGain)
    }

    @Test func missingClipsFallBackToSynth() {
        let none = FeelClipLibrary.load { _ in nil }
        #expect(!none.usesClipEngine)
        #expect(none.skid == nil && none.wind == nil && none.trafficBed == nil)
        // One band missing is still a fallback: a partial engine would have a hole in the rpm sweep.
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16)!
        let partial = FeelClipLibrary.load { $0 == "wz_engine_high" ? nil : buffer }
        #expect(!partial.usesClipEngine)
        #expect(FeelClipLibrary.load { _ in buffer }.usesClipEngine)
    }

    @Test func bundledClipsDecode() {
        let library = FeelClipLibrary.load(bandRpm: FeelClipLibrary.manifestBandRpm())
        #expect(library.usesClipEngine)
        #expect(library.skid != nil && library.wind != nil && library.trafficBed != nil)
        #expect(library.bandRpm == FeelClipMix.defaultBandRpm)
    }
}
