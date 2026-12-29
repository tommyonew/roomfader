import Foundation
import SpeakerProtocol
import Testing
@testable import SpeakerAudio
@testable import SpeakerBluetooth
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
        var isOver = false
        Task {
            await bench.speaker.end()
            isOver = true
        }
        await bench.clock.advance(by: .milliseconds(99))
        try #require(bench.sound.engine.isRunning)
        samples += try bench.sound.render(frames: 4_800)
        #expect(largestJump(in: samples + [0, 0]) < 0.001)
        #expect(!isOver)

        await bench.clock.advance(by: .milliseconds(1))
        #expect(!bench.sound.engine.isRunning)
        #expect(isOver)
    }

    /// The sound has only 0.1 seconds, so it doesn't wait for the next turn.
    @Test func theFadeBeginsInTheTurnOfTheEnd() async throws {
        let bench = Bench()
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.018)
        Task { await bench.speaker.end() }
        await Task.yield()
        let samples = try bench.sound.render(frames: 4_800)
        #expect(samples.suffix(2_400).allSatisfy { abs($0) < 0.0001 })
    }

    @Test func thePhonesAreSentAwayAndNothingStartsTheMusicAgain() async throws {
        let bench = Bench()
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        await bench.clock.letTasksRun()
        _ = bench.radio.newCalls()
        Task { await bench.speaker.end() }
        await bench.clock.letTasksRun()
        #expect(bench.radio.newCalls() == ["withdraw"])
        #expect(bench.speaker.phoneCount == 0)

        // It was on the way when the speaker stopped.
        #expect(!bench.radio.isTaken([[1, 9, 1, 100], [1, 10, 4, 1]]))
        // The window is still there for a moment, and its controls too.
        bench.speaker.apply(.setPlaying(true))
        bench.speaker.apply(.setVolume(Volume(percent: 100)))
        #expect(try await bench.loudness() == 0)
        await bench.clock.advance(by: .milliseconds(100))
        #expect(try await bench.loudness() == nil)
        bench.speaker.begin()
        #expect(bench.radio.newCalls() == [])
    }

    /// The timer ends too, so that nothing of the speaker goes on.
    @Test func afterTheEndNothingIsReportedAnyMore() async {
        let bench = Bench()
        bench.open()
        // A second begin must not report the sound a second time, because the end would stop only one of them.
        bench.speaker.begin()
        bench.speaker.apply(.setPlaying(true))
        Task { await bench.speaker.end() }
        await bench.clock.advance(by: .seconds(200))
        #expect(bench.speaker.state.battery == Battery(percent: 100))
        #expect(bench.clock.sleeperCount == 0)
    }

    /// Nothing is heard any more. So the state doesn't say that it plays, and the silence costs no battery.
    @Test func afterTheEndTheSpeakerIsPausedAndItsControlsDoNothing() async {
        let bench = Bench()
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(120))
        Task { await bench.speaker.end() }
        await bench.clock.letTasksRun()
        #expect(!bench.speaker.state.isPlaying)
        bench.speaker.apply(.setPlaying(true))
        #expect(!bench.speaker.state.isPlaying)
        bench.clock.jump(by: .seconds(240))
        bench.speaker.apply(.setVolume(Volume(percent: 100)))
        #expect(bench.speaker.state.volume == Volume(percent: 30))
        #expect(bench.speaker.state.battery == Battery(percent: 99))
        bench.speaker.charge()
        #expect(bench.speaker.state.battery == Battery(percent: 99))
    }

    /// A person closes the app twice, for example. Both have to wait, or the app quits in the middle of the fade.
    @Test func aSecondEndWaitsForTheSameFade() async {
        let bench = Bench()
        bench.open()
        _ = bench.radio.newCalls()
        var ended = 0
        for _ in 1...2 {
            Task {
                await bench.speaker.end()
                ended += 1
            }
            await bench.clock.advance(by: .milliseconds(49))
        }
        await bench.clock.advance(by: .milliseconds(1))
        #expect(ended == 0)
        await bench.clock.advance(by: .milliseconds(1))
        #expect(ended == 2)
        #expect(bench.radio.newCalls() == ["withdraw"])
    }

    /// The first try comes in the middle of the fade, the second one after it. The advertising has failed too.
    @Test(arguments: [50, 100]) func afterTheEndNothingCanBeTriedAgain(milliseconds: Int) async {
        let bench = Bench(isOutputThere: false)
        bench.open()
        bench.radio.report(.advertisingStarted(NSError(domain: "CBErrorDomain", code: 9)))
        #expect(bench.speaker.problems.count == 2)
        Task { await bench.speaker.end() }
        await bench.clock.advance(by: .milliseconds(milliseconds))
        _ = bench.radio.newCalls()
        bench.isOutputThere = true
        bench.speaker.tryAgain()
        #expect(!bench.sound.engine.isRunning)
        #expect(bench.radio.newCalls() == [])
    }

    @Test func aSpeakerThatEndedBeforeItsBeginningNeverOpens() async {
        let bench = Bench()
        Task { await bench.speaker.end() }
        await bench.clock.letTasksRun()
        bench.speaker.begin()
        #expect(bench.radio.newCalls() == [])
        #expect(!bench.sound.engine.isRunning)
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
