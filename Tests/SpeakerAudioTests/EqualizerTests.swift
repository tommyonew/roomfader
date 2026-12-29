import SpeakerProtocol
import Testing
@testable import SpeakerAudio

@MainActor @Suite struct EqualizerTests {
    /// The frequencies are typed in from SPEC 3.3. The tolerance is a tenth of a decibel, a fifth of the smallest step.
    @Test(arguments: [(.bass, 80), (.lowMid, 250), (.mid, 1000), (.highMid, 3500), (.treble, 10000)] as [(Band, Int)])
    func aBandAtSixDecibelsIsSixDecibelsLouder(band: Band, hertz: Int) throws {
        #expect(abs(try change(of: hertz, when: band, isAt: 6) - 6) < 0.1)
    }

    @Test(arguments: [(.bass, 80), (.lowMid, 250), (.mid, 1000), (.highMid, 3500), (.treble, 10000)] as [(Band, Int)])
    func aBandAtMinusTwelveDecibelsIsTwelveDecibelsQuieter(band: Band, hertz: Int) throws {
        #expect(abs(try change(of: hertz, when: band, isAt: -12) + 12) < 0.1)
    }

    /// The width of a peak is measured where half of its decibels are left. 1.5 octaves are three quarters
    /// of an octave to each side: the frequency divided by 1.68, and times 1.68.
    /// Near 24 kHz, half the sample rate, every digital filter gets narrower. So the treble may be 1 dB off.
    @Test(arguments: [
        (.bass, 48, 134, 0.1), (.lowMid, 148, 420, 0.1), (.mid, 594, 1682, 0.1), (.highMid, 2082, 5886, 0.1),
        (.treble, 5946, 16818, 1),
    ] as [(Band, Int, Int, Double)])
    func aBandIsOneAndAHalfOctavesWide(band: Band, low: Int, high: Int, tolerance: Double) throws {
        #expect(abs(try change(of: low, when: band, isAt: 6) - 3) < tolerance)
        #expect(abs(try change(of: high, when: band, isAt: 6) - 3) < tolerance)
    }

    /// Even at 12 dB, the change is smaller than a tenth of a decibel. Nobody hears that.
    @Test(arguments: [(.bass, 3500), (.lowMid, 10000), (.highMid, 80), (.treble, 250)] as [(Band, Int)])
    func aToneThreeBandsAwayHardlyChanges(band: Band, hertz: Int) throws {
        #expect(abs(try change(of: hertz, when: band, isAt: 12)) < 0.1)
    }

    /// How many decibels a tone gains when one band moves away from 0. Half a second holds
    /// a whole number of cycles of every even frequency.
    private func change(of hertz: Int, when band: Band, isAt gain: Double) throws -> Double {
        let sound = try speaker(playing: tone(hertz), state())
        _ = try sound.render(frames: second / 4)
        let before = amplitude(of: hertz, in: try sound.render(frames: second / 2))
        var equalizer = Equalizer.flat
        equalizer[band] = Gain(decibels: gain)
        sound.apply(state(equalizer))
        _ = try sound.render(frames: second / 4)
        return decibels(amplitude(of: hertz, in: try sound.render(frames: second / 2)) / before)
    }
}
