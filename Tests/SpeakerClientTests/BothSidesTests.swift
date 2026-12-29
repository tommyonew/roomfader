import Foundation
import SpeakerClient
import SpeakerProtocol
import SpeakerSimulator
import Testing

/// The session against the simulated speaker.
@MainActor @Suite(.timeLimit(.minutes(1))) struct BothSidesTests {
    let clock = TestClock()
    let speaker: SimulatedSpeaker
    let session: SpeakerSession

    init() {
        speaker = SimulatedSpeaker(clock: clock)
        session = SpeakerSession(finder: SimulatedFinder(speaker: speaker), clock: clock)
    }

    private var bothSidesEqual: SessionState { .connected(to: speaker.nearby, showing: speaker.state) }

    private func connect() async {
        session.startSearch()
        session.connect(to: speaker.nearby)
        await clock.advance(by: .seconds(1))
    }

    @Test func aDragOfTwoHundredValuesEndsAtTheLastOne() async {
        await connect()
        let values = Array(1...100) + (0..<100).reversed()
        #expect(values.count == 200)
        for value in values {
            session.send(.setVolume(Volume(percent: value)))
            await clock.advance(by: .milliseconds(5))
            #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: value)))
        }
        await clock.advance(by: .seconds(1))
        #expect(speaker.state == speakerState(volume: 0))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 0)))
    }

    @Test func aChangeOnTheSpeakerReachesThePhone() async {
        await connect()
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        await clock.advance(by: .seconds(1))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
    }

    @Test func aLinkThatDropsOnceComesBack() async {
        await connect()
        speaker.dropLink()
        speaker.change { $0.apply(.setVolume(Volume(percent: 55))) }
        #expect(session.state == .reconnecting(to: speaker.nearby, last: speakerState(volume: 30), attempt: 1))
        await clock.advance(by: .seconds(1))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
        await clock.advance(by: .seconds(60))
        #expect(session.state == .connected(to: speaker.nearby, showing: speakerState(volume: 55)))
    }

    @Test(arguments: UInt64(1)...200) func randomFaultsEndWithBothSidesEqual(seed: UInt64) async {
        var random = SeededRandom(seed: seed)
        var drops = 0
        await connect()
        for _ in 0..<60 {
            doSomething(using: &random)
            await clock.advance(by: .milliseconds(Int.random(in: 0...400, using: &random)))
            if case .reconnecting = session.state { drops += 1 }
        }
        speaker.isInReach = true
        await clock.advance(by: .seconds(60))
        beginAgain()
        await clock.advance(by: .seconds(60))
        #expect(session.state == bothSidesEqual, "seed \(seed)")
        #expect(drops > 0, "seed \(seed) had no faults")
    }

    /// Most of the time the person moves a control, and every fourth write goes wrong.
    private func doSomething(using random: inout SeededRandom) {
        beginAgain()
        switch Int.random(in: 0..<20, using: &random) {
        case 0: speaker.dropLink()
        case 1: speaker.isInReach.toggle()
        case 2: session.disconnect()
        case 3: speaker.change { $0.drainBattery(afterPlayingFor: .seconds(600)) }
        case 4...6:
            let command = anyCommand(using: &random)
            speaker.change { $0.apply(command) }
        default:
            if Int.random(in: 0..<4, using: &random) == 0, let fault = SpeakerFault.allCases.randomElement(using: &random) {
                speaker.faults.append(fault)
            }
            session.send(anyCommand(using: &random))
        }
    }

    /// What a person does who wants to be connected.
    private func beginAgain() {
        session.startSearch()
        session.connect(to: speaker.nearby)
    }

    private func anyCommand(using random: inout SeededRandom) -> SpeakerCommand {
        let gain = Gain(steps: Int.random(in: Gain.range, using: &random))
        return switch Int.random(in: 0..<4, using: &random) {
        case 0: .setVolume(Volume(percent: Int.random(in: Volume.range, using: &random)))
        case 1: .setGain(Band.allCases.randomElement(using: &random) ?? .bass, gain)
        case 2: .setEqualizer((Preset.allCases.randomElement(using: &random) ?? .flat).equalizer)
        default: .setPlaying(Bool.random(using: &random))
        }
    }
}

/// SplitMix64. The same seed gives the same run again.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
