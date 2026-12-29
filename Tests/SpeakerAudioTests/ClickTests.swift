import SpeakerProtocol
import Testing
@testable import SpeakerAudio

private let limit = 0.001
private let raised = Equalizer(bass: 12, lowMid: 12, mid: 12, highMid: 12, treble: 12)
private let lowered = Equalizer(bass: -12, lowMid: -12, mid: -12, highMid: -12, treble: -12)

/// A change while the music plays is a short slide and not a jump.
///
/// The tone has an amplitude of 0.2, so a sudden change jumps by up to 0.2. The limit is 60 dB below full scale.
@MainActor @Suite struct ClickTests {
    @Test(arguments: [(100, 0), (0, 100), (100, 50), (40, 41)])
    func aChangeOfVolumeDoesNotClick(old: Int, new: Int) throws {
        #expect(try jump(from: state(volume: old), to: state(volume: new)) < limit)
    }

    @Test(arguments: [true, false]) func pausingAndPlayingDoNotClick(isPlaying: Bool) throws {
        #expect(try jump(from: state(isPlaying: !isPlaying), to: state(isPlaying: isPlaying)) < limit)
    }

    @Test(arguments: [(.flat, raised), (raised, lowered), (lowered, .flat)] as [(Equalizer, Equalizer)])
    func aChangeOfGainDoesNotClick(old: Equalizer, new: Equalizer) throws {
        #expect(try jump(from: state(old), to: state(new)) < limit)
    }

    /// A slider sends its next value before the slide to the last one has ended.
    @Test func aFastDragDoesNotClick() throws {
        let sound = try speaker(playing: tone(100), state(volume: 0))
        var samples: [Float] = []
        for volume in [100, 20, 90, 0, 60, 100, 10, 80] {
            sound.apply(state(volume: volume))
            samples += try sound.render(frames: 700)
        }
        #expect(largestJump(in: samples) < limit)
    }

    /// Each sample of this loop is its own place in the loop, as a share of a second.
    @Test func afterAPauseTheMusicGoesOnWhereItStopped() throws {
        let sound = try speaker(playing: (0..<second).map { Float($0) / Float(second) }, state())
        _ = try sound.render(frames: second / 4)
        sound.apply(state(isPlaying: false))
        _ = try sound.render(frames: second / 2)
        sound.apply(state())
        let samples = try sound.render(frames: second / 4)
        let place = try #require(samples.last)
        // Half a second was played. The slide into the pause and out of it may add a little.
        #expect(place > 0.49 && place < 0.55)
    }

    /// The first change comes at the crest of the tone, where a jump would be largest.
    private func jump(from old: SpeakerState, to new: SpeakerState) throws -> Double {
        let sound = try speaker(playing: tone(100), old)
        var samples = try sound.render(frames: second + 120)
        sound.apply(new)
        samples += try sound.render(frames: second / 4)
        return largestJump(in: samples.suffix(second / 2))
    }
}
