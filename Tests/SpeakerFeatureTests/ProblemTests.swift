import Foundation
import Observation
import SpeakerAudio
import SpeakerClient
import SpeakerProtocol
import Synchronization
import Testing
@testable import SpeakerBluetooth
@testable import SpeakerFeature

@MainActor @Suite(.timeLimit(.minutes(1))) struct ProblemTests {
    private let bench = Bench()
    private let noOutput = SpeakerProblem.sound(.cannotStart(code: -10875))

    @Test func aSoundThatCannotStartIsShownAndCanBeTriedAgain() async throws {
        let bench = Bench(isOutputThere: false)
        bench.open()
        #expect(bench.speaker.problems == [noOutput])
        bench.speaker.tryAgain()
        #expect(bench.speaker.problems == [noOutput])
        #expect(try await bench.loudness() == nil)

        bench.isOutputThere = true
        _ = bench.radio.newCalls()
        bench.speaker.tryAgain()
        #expect(bench.speaker.problems == [])
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.018)
        // Bluetooth was not broken, so the phones are still there.
        #expect(bench.speaker.phoneCount == 2)
        #expect(bench.radio.newCalls() == [])
    }

    @Test func withoutSoundACommandToPlayIsAnsweredAndThenTakenBack() async {
        let bench = Bench(isOutputThere: false)
        bench.open()
        bench.radio.write([1, 9, 4, 1])
        await bench.clock.letTasksRun()
        #expect(!bench.speaker.state.isPlaying)
        #expect(bench.radio.newStates(for: red) == [
            [1, 9, 1, 30, 100, 0, 0, 0, 0, 0], [1, 9, 0, 30, 100, 0, 0, 0, 0, 0],
        ])
        #expect(bench.radio.newStates(for: blue) == [
            [1, 0, 1, 30, 100, 0, 0, 0, 0, 0], [1, 0, 0, 30, 100, 0, 0, 0, 0, 0],
        ])
        await bench.clock.advance(by: .seconds(10))
        #expect(bench.radio.newStates(for: red) == [])
    }

    /// Headphones are pulled out, and there is no other output. When one comes, the music waits for a person.
    @Test(arguments: [true, false])
    func aSoundThatBreaksOffPausesTheSpeakerAndStaysPausedAfterTheRepair(byItself: Bool) async throws {
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        await bench.clock.letTasksRun()
        bench.clock.jump(by: .seconds(70))
        bench.isOutputThere = false
        await bench.changeTheOutput()
        #expect(bench.speaker.problems == [noOutput])
        #expect(bench.radio.newStates(for: red).last == [1, 0, 0, 30, 100, 0, 0, 0, 0, 0])

        bench.clock.jump(by: .seconds(1000))
        bench.isOutputThere = true
        if byItself { await bench.changeTheOutput() } else { bench.speaker.tryAgain() }
        #expect(bench.speaker.problems == [])
        #expect(try await bench.loudness() == 0)

        // Only the 70 seconds before were heard, and 50 more make a percent.
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.018)
        bench.clock.jump(by: .seconds(50))
        bench.speaker.apply(.setPlaying(false))
        #expect(bench.speaker.state.battery == Battery(percent: 99))
    }

    /// The notice of a new output comes between the failure and the next turn of the speaker.
    @Test func anOutputThatIsBackAtOnceStaysSilentAfterThePhonesHeardOfAPause() async throws {
        try await playMusic()
        bench.isOutputThere = false
        bench.announceAnotherOutput()
        await Task.yield()
        bench.isOutputThere = true
        bench.announceAnotherOutput()
        let samples = try await bench.firstSamples()
        #expect(isSilent(samples))
        #expect(bench.radio.newStates(for: red) == [[1, 0, 0, 30, 100, 0, 0, 0, 0, 0]])
        #expect(try await bench.loudness() == 0)
    }

    /// Both notices wait already, so the failure is over before the speaker has a turn.
    @Test func aFailureBetweenTwoNoticesPausesTheSpeakerToo() async throws {
        try await playMusic()
        bench.nextFailures = [-10875]
        bench.announceAnotherOutput()
        bench.announceAnotherOutput()
        let samples = try await bench.firstSamples()
        #expect(isSilent(samples))
        #expect(!bench.speaker.state.isPlaying)
        #expect(bench.radio.newStates(for: red) == [[1, 0, 0, 30, 100, 0, 0, 0, 0, 0]])
        #expect(bench.speaker.problems == [])
        #expect(try await bench.loudness() == 0)
    }

    /// The system only moves the sound, so nothing is broken.
    @Test func theMusicGoesOnAtTheSameVolumeInAnotherOutput() async throws {
        try await playMusic()
        await bench.changeTheOutput()
        #expect(bench.speaker.state.isPlaying)
        #expect(bench.radio.newStates(for: red) == [])
        #expect(try await bench.loudness() == 0.018)
    }

    @Test func aSecondFailureShowsItsOwnCode() async {
        bench.open()
        bench.isOutputThere = false
        await bench.changeTheOutput()
        bench.nextFailures = [-10851]
        bench.speaker.tryAgain()
        #expect(bench.speaker.problems == [.sound(.cannotStart(code: -10851))])
    }

    /// A second failure must not outlive the repair that the sound makes by itself.
    @Test func afterATryThatFailedTheSoundStillRepairsItself() async {
        bench.open()
        bench.isOutputThere = false
        await bench.changeTheOutput()
        bench.speaker.tryAgain()
        #expect(bench.speaker.problems == [noOutput])
        bench.isOutputThere = true
        await bench.changeTheOutput()
        #expect(bench.speaker.problems == [])
    }

    @Test(arguments: [BluetoothProblem.off, .notAllowed, .notSupported])
    func withoutBluetoothTheMacPlaysOnAndThePhonesComeBackLater(problem: BluetoothProblem) async throws {
        bench.open()
        bench.radio.report(.status(.blocked(problem)))
        #expect(bench.speaker.problems == [.bluetooth(problem)])
        #expect(bench.speaker.phoneCount == 0)
        _ = bench.radio.newCalls()
        bench.speaker.tryAgain()
        #expect(bench.radio.newCalls() == [])
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.018)

        bench.radio.report(.status(.ready))
        #expect(bench.speaker.problems == [])
        #expect(bench.radio.newCalls() == ["offerService"])
    }

    /// 9 is `CBError.alreadyAdvertising`.
    @Test func aSpeakerThatPhonesCannotFindIsShownAndCanBeTriedAgain() {
        bench.open()
        bench.radio.report(.advertisingStarted(NSError(domain: "CBErrorDomain", code: 9)))
        #expect(bench.speaker.problems == [.advertising(code: 9)])
        _ = bench.radio.newCalls()
        bench.speaker.tryAgain()
        #expect(bench.radio.newCalls() == ["withdraw", "turnOn", "offerService"])
        bench.radio.report(.serviceAdded(nil))
        #expect(bench.radio.newCalls() == ["advertise Kitchen"])
        bench.radio.report(.advertisingStarted(nil))
        #expect(bench.speaker.problems == [])
    }

    @Test func twoProblemsAreShownTogether() {
        let bench = Bench(isOutputThere: false)
        bench.open()
        bench.radio.report(.status(.blocked(.off)))
        #expect(bench.speaker.problems == [noOutput, .bluetooth(.off)])
    }

    /// The window is drawn again only when the observed values tell it.
    @Test func theWindowHearsThatTheSoundIsRepaired() {
        let bench = Bench(isOutputThere: false)
        bench.open()
        let isChanged = Mutex(false)
        withObservationTracking { _ = bench.speaker.problems } onChange: { isChanged.withLock { $0 = true } }
        bench.isOutputThere = true
        bench.speaker.tryAgain()
        #expect(isChanged.withLock { $0 })
    }

    private func playMusic() async throws {
        bench.open()
        bench.speaker.apply(.setPlaying(true))
        #expect(try await bench.loudness() == 0.018)
        _ = bench.radio.newStates(for: red)
    }

    /// Less than a millionth of full scale, which is 120 dB below it.
    private func isSilent(_ samples: [Float]) -> Bool { samples.allSatisfy { abs($0) < 0.000001 } }
}
