import Accelerate
import SpeakerProtocol
import Testing
@testable import SpeakerAudio

private let music = Music.loop()

@MainActor @Suite struct MusicTests {
    @Test func theLoopIsTheSameEveryTime() throws {
        let samples = try play(SpeakerSound(output: .memory), .flat)
        #expect(try samples == play(SpeakerSound(output: .memory), .flat))

        // The second time through is like the first, once the sound has faded in.
        let half = second / 2
        let first = Array(samples[half..<second])
        let again = Array(samples[(music.count + half)..<(music.count + second)])
        #expect(peak(of: first) > 0.1)
        #expect(peak(of: vDSP.subtract(first, again)) < 0.00001)
    }

    /// The jump is measured from the last two samples of the loop to its first one. The limit is 80 dB below full scale.
    @Test(arguments: [.flat, raised]) func theLoopStartsAgainWithoutAClick(equalizer: Equalizer) throws {
        let samples = try play(SpeakerSound(output: .memory, loop: music), equalizer)
        let start = music.count
        // A note still sounds here. So a cut would be a jump.
        #expect(abs(samples[start]) > 0.001)
        #expect(largestJump(in: samples[(start - 2)...start]) < 0.0001)
    }

    /// The notes end on a half beat, which is 14,400 samples long. A new note begins at zero, so only a note
    /// that is cut before it has faded out can jump there. The limit is 60 dB below full scale, because the
    /// chords themselves bend a little.
    @Test func noNoteIsCutBeforeItsEnd() {
        for start in stride(from: 14_400, to: music.count, by: 14_400) {
            #expect(largestJump(in: music[(start - 2)...start]) < 0.001, "sample \(start)")
        }
    }

    /// The drums are measured by their hiss, which the bass and the chords hardly have. Without the hat, it is
    /// below 0.012 on every half beat that has no snare.
    @Test(arguments: 0..<4) func theHatPlaysOnEachHalfBeatAndTheSnareOnTwoBeats(bar: Int) {
        let hiss = (0..<8).map { half in level(of: steps(in: beginning(of: half, in: bar, lasting: 480))) }
        for half in [0, 1, 3, 4, 5, 7] { #expect(hiss[half] > 0.03, "half beat \(half)") }
        // The snare comes on top of the hat: 1.3 times as much hiss as on the next half beat, and the same without it.
        for half in [2, 6] { #expect(hiss[half] > 1.15 * hiss[half + 1], "half beat \(half)") }
    }

    /// The bass begins on beats 0, 1.5, 2.5 and 3.5, the kick only on 0 and 2.5.
    @Test(arguments: 0..<4) func theKickPlaysWithTheBassOnTwoBeats(bar: Int) {
        let low = (0..<8).map { half in level(of: smooth(beginning(of: half, in: bar, lasting: 4_800))) }
        #expect(low[0] > 1.15 * low[3])
        #expect(low[5] > 1.15 * low[7])
    }

    @Test func allBandsAtTwelveDoNotClip() throws {
        let loudest = peak(of: try play(SpeakerSound(output: .memory, loop: music), raised))
        #expect(loudest <= 1)
        // More room than needed would make the speaker quiet.
        #expect(loudest > 0.8)
    }

    /// What a band adds at 12 dB is at least a fifth of the music without it.
    @Test(arguments: Band.allCases) func eachBandHasSomethingToChange(band: Band) throws {
        var equalizer = Equalizer.flat
        equalizer[band] = Gain(decibels: 12)
        let before = try play(SpeakerSound(output: .memory, loop: music), .flat, seconds: 3)
        let after = try play(SpeakerSound(output: .memory, loop: music), equalizer, seconds: 3)
        #expect(level(of: vDSP.subtract(after, before)) / level(of: before) > 0.2)
    }

    /// At full volume, the whole loop and a second of the next time, or only its beginning.
    private func play(_ sound: SpeakerSound, _ equalizer: Equalizer, seconds: Int? = nil) throws -> [Float] {
        sound.apply(state(equalizer))
        try sound.start()
        return try sound.render(frames: seconds.map { $0 * second } ?? music.count + second)
    }

    /// A half beat is 14,400 samples long.
    private func beginning(of half: Int, in bar: Int, lasting frames: Int) -> [Float] {
        Array(music[((bar * 8 + half) * 14_400)...].prefix(frames))
    }

    /// From each sample to the next. Only high sounds make large steps.
    private func steps(in samples: [Float]) -> [Float] { zip(samples, samples.dropFirst()).map { $1 - $0 } }

    /// The mean of 96 neighbours, which leaves little above 500 hertz.
    private func smooth(_ samples: [Float]) -> [Float] {
        (0..<(samples.count - 96)).map { vDSP.mean(samples[$0..<($0 + 96)]) }
    }
}
