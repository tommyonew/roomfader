import SpeakerProtocol
import Testing
@testable import SpeakerAudio
@testable import SpeakerFeature

@MainActor @Suite(.timeLimit(.minutes(1))) struct EndTests {
    /// The tone stops at its peak, so a sudden end is a jump of 0.2.
    @Test func theMusicFadesOutBeforeTheOutputCloses() async throws {
        let bench = Bench(hertz: 100)
        bench.open()
        bench.speaker.apply(.setVolume(Volume(percent: 100)))
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.2)
        var samples = try bench.sound.render(frames: 120)
        let end = Task { await bench.speaker.end() }
        await bench.clock.advance(by: .milliseconds(99))
        try #require(bench.sound.engine.isRunning)
        samples += try bench.sound.render(frames: 4_800)
        #expect(largestJump(in: samples + [0, 0]) < 0.001)

        await bench.clock.advance(by: .milliseconds(1))
        #expect(!bench.sound.engine.isRunning)
        await end.value
    }

    @Test func thePhonesAreSentAwayAndNothingStartsTheMusicAgain() async throws {
        let bench = Bench()
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        await bench.clock.letTasksRun()
        _ = bench.radio.newCalls()
        let end = Task { await bench.speaker.end() }
        await bench.clock.letTasksRun()
        #expect(bench.radio.newCalls() == ["withdraw"])
        #expect(bench.speaker.phoneCount == 0)

        // It was on the way when the speaker stopped.
        bench.radio.write([1, 9, 1, 100], [1, 10, 4, 1])
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0)
        await bench.clock.advance(by: .milliseconds(100))
        await end.value
        #expect(try await bench.loudness() == nil)
        bench.speaker.begin()
        #expect(bench.radio.newCalls() == [])
    }

    /// The state still says that it plays, but the music has ended. So the battery may not run down.
    @Test func afterTheEndNothingIsReportedAnyMore() async {
        let bench = Bench()
        bench.open()
        // A second begin must not report the sound a second time, because the end would stop only one of them.
        bench.speaker.begin()
        bench.speaker.apply(.setPlaying(true))
        let end = Task { await bench.speaker.end() }
        await bench.clock.advance(by: .seconds(200))
        await end.value
        #expect(bench.speaker.state.battery == Battery(percent: 100))
    }

    @Test func anAppThatNeverBeganHasNothingToEnd() async {
        let bench = Bench()
        var isOver = false
        Task {
            await bench.speaker.end()
            isOver = true
        }
        await bench.clock.letTasksRun()
        #expect(isOver)
        #expect(bench.radio.newCalls() == [])
    }

    /// The largest jump away from the line through the two samples before, as in SpeakerAudioTests.
    /// A smooth sound stays close to that line, and a click doesn't.
    private func largestJump(in samples: [Float]) -> Double {
        zip(samples, zip(samples.dropFirst(), samples.dropFirst(2)))
            .map { Double(abs($1.1 - 2 * $1.0 + $0)) }.max() ?? .infinity
    }
}
