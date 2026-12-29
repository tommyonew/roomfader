import SpeakerProtocol
import Testing
@testable import SpeakerAudio

@MainActor @Suite struct VolumeTests {
    /// 0.5 times 0.5 is 0.25. The tolerance is a thousandth of the full volume.
    @Test func volumeFiftyIsAQuarterOfTheAmplitude() throws {
        let sound = try speaker(playing: tone(1000), state(volume: 100))
        _ = try sound.render(frames: second / 4)
        let full = amplitude(of: 1000, in: try sound.render(frames: second / 2))
        sound.apply(state(volume: 50))
        _ = try sound.render(frames: second / 4)
        let half = amplitude(of: 1000, in: try sound.render(frames: second / 2))
        #expect(abs(half / full - 0.25) < 0.001)
    }

    @Test func fullVolumeLeavesTheSoundAsItIs() throws {
        let sound = try speaker(playing: tone(1000, amplitude: 0.2), state(volume: 100))
        _ = try sound.render(frames: second / 4)
        #expect(abs(amplitude(of: 1000, in: try sound.render(frames: second / 2)) - 0.2) < 0.0002)
    }

    /// The second state has two bands up, because a filter rings on for a moment after its input is silent.
    @Test(arguments: [state(volume: 0), state(volume: 0, Equalizer(bass: 12, treble: 12))])
    func volumeZeroIsSilent(silent: SpeakerState) throws {
        #expect(try isSilent(after: silent))
    }

    @Test(arguments: [state(isPlaying: false), state(Equalizer(bass: 12, treble: 12), isPlaying: false)])
    func aPausedSpeakerIsSilent(paused: SpeakerState) throws {
        #expect(try isSilent(after: paused))
    }

    @Test func isSilentUntilItGetsAState() throws {
        let sound = SpeakerSound(output: .memory, loop: tone(1000))
        try sound.start()
        #expect(try sound.render(frames: second / 4).allSatisfy { $0 == 0 })
    }

    /// Whether nothing is left a quarter of a second after a loud speaker got this state.
    /// The limit is 120 dB below full scale, which no loudspeaker can play.
    private func isSilent(after state: SpeakerState) throws -> Bool {
        var loud = state
        loud.volume = Volume(percent: 100)
        loud.isPlaying = true
        let sound = try speaker(playing: tone(100), loud)
        let before = try sound.render(frames: second / 4)
        try #require(before.contains { $0 > 0.1 })
        sound.apply(state)
        _ = try sound.render(frames: second / 4)
        return peak(of: try sound.render(frames: second / 4)) < 0.000001
    }
}
