import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth
@testable import SpeakerFeature

@MainActor @Suite(.timeLimit(.minutes(1))) struct StateTests {
    private let bench = Bench()

    /// The tone has an amplitude of 0.2, and the volume as a share is squared: 0.3 * 0.3 * 0.2 = 0.018.
    @Test func theSoundFollowsTheState() async throws {
        bench.open()
        #expect(try await bench.loudness() == 0)
        bench.radio.write([1, 1, 4, 1])
        #expect(try await bench.loudness() == 0.018)
        bench.radio.write([1, 2, 1, 40])
        bench.radio.write([1, 3, 1, 50])
        #expect(try await bench.loudness() == 0.05)
        bench.speaker.apply(.setVolume(Volume(percent: 100)))
        #expect(try await bench.loudness() == 0.2)
        bench.radio.write([1, 4, 4, 0])
        #expect(try await bench.loudness() == 0)
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.2)
    }

    /// 1000 Hz is the middle of a band. 6 dB make its amplitude 1.995 times as large.
    @Test func theBandsFollowTheState() async throws {
        bench.open()
        bench.speaker.apply(.setVolume(Volume(percent: 100)))
        bench.speaker.apply(.setPlaying(true))
        bench.speaker.apply(.setGain(.mid, Gain(decibels: 6)))
        let raised = try await bench.loudness() ?? 0
        #expect(abs(raised - 0.399) < 0.005)
        bench.speaker.apply(.setEqualizer(.flat))
        #expect(try await bench.loudness() == 0.2)
    }

    /// Bytes: version, number, playing, volume, battery, five gains in half decibels.
    @Test func aChangeOnTheMacIsSentToEveryPhone() {
        bench.open()
        #expect(bench.speaker.phoneCount == 2)
        let steps: [(command: SpeakerCommand, state: [UInt8])] = [
            (.setVolume(Volume(percent: 70)), [1, 0, 0, 70, 100, 0, 0, 0, 0, 0]),
            (.setPlaying(true), [1, 0, 1, 70, 100, 0, 0, 0, 0, 0]),
            (.setGain(.treble, Gain(decibels: -3)), [1, 0, 1, 70, 100, 0, 0, 0, 0, 0xFA]),
            (.setEqualizer(Preset.warm.equalizer), [1, 0, 1, 70, 100, 8, 5, 0, 0xFD, 0xFC]),
            (.setPlaying(false), [1, 0, 0, 70, 100, 8, 5, 0, 0xFD, 0xFC]),
        ]
        for step in steps {
            bench.speaker.apply(step.command)
            #expect(bench.radio.newStates(for: red) == [step.state])
            #expect(bench.radio.newStates(for: blue) == [step.state])
        }
        #expect(bench.speaker.state.volume == Volume(percent: 70))
        #expect(!bench.speaker.state.isPlaying)
    }

    @Test func nothingOpensBeforeTheAppBeginsAndItBeginsOnce() async throws {
        #expect(bench.radio.newCalls() == [])
        #expect(try await bench.loudness() == nil)
        bench.speaker.apply(.setPlaying(true))
        #expect(!bench.speaker.state.isPlaying)
        bench.speaker.begin()
        #expect(bench.radio.newCalls() == ["turnOn"])
        #expect(try await bench.loudness() == 0)
        bench.radio.report(.status(.ready))
        bench.radio.report(.serviceAdded(nil))
        #expect(bench.radio.newCalls() == ["offerService", "advertise Kitchen"])
        bench.speaker.begin()
        #expect(bench.radio.newCalls() == [])
    }
}
