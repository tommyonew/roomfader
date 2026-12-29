import SpeakerClient
import SpeakerProtocol
import SpeakerSimulator
import Testing

/// What has to happen in the runs, so that they prove something.
private enum Event: Hashable {
    case attempt(Int), firstConnectionFailed, lost, triedAgain, blocked, blockedWhileReconnecting

    static let needed = (1...5).map(attempt) + [firstConnectionFailed, lost, triedAgain, blocked, blockedWhileReconnecting]
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct RandomRunTests {
    @Test func randomFaultsEndWithBothSidesEqual() async {
        var counts: [Event: Int] = [:]
        for seed in UInt64(1)...200 {
            let run = RandomRun(seed: seed)
            await run.play()
            counts.merge(run.counts, uniquingKeysWith: +)
        }
        for event in Event.needed {
            #expect(counts[event, default: 0] >= 20, "\(event) is too rare in 200 runs")
        }
    }
}

/// One person, one phone and one simulated speaker. The seed decides everything that happens.
@MainActor private final class RandomRun {
    private(set) var counts: [Event: Int] = [:]
    private let seed: UInt64
    private var random: SeededRandom
    private let clock = TestClock()
    private let radio = TestFinder()
    private let speaker: SimulatedSpeaker
    private let session: SpeakerSession
    private var isBluetoothOff = false

    init(seed: UInt64) {
        self.seed = seed
        random = SeededRandom(seed: seed)
        speaker = SimulatedSpeaker(clock: clock)
        let finder = WatchedFinder(SimulatedFinder(speaker: speaker, radio: radio))
        session = SpeakerSession(finder: finder, clock: clock)
        finder.onLink = { [weak self] in self?.countTry() }
    }

    func play() async {
        for _ in 0..<60 {
            stayConnected()
            somethingHappens()
            // Five tries need almost a minute, so the time runs faster while there is no connection.
            await clock.advance(by: .milliseconds(isConnected ? number(below: 400) : number(below: 10_000)))
            if number(below: 40) == 0 { await comeToRest() }
        }
        await comeToRest()
    }

    /// When nothing goes wrong any more, both sides must show the same.
    private func comeToRest() async {
        speaker.isInReach = true
        switchBluetooth(off: false)
        // A try that is almost out of time may still fail. The person acts after that.
        await clock.advance(by: .seconds(20))
        stayConnected()
        await clock.advance(by: .seconds(20))
        #expect(session.state == .connected(to: speaker.nearby, showing: speaker.state), "seed \(seed)")
    }

    private func somethingHappens() {
        switch number(below: 40) {
        case 0: speaker.dropLink()
        case 1: speaker.isInReach = false
        case 2: switchBluetooth(off: true)
        case 3: session.disconnect()
        case 4: speaker.change { $0.drainBattery(afterPlayingFor: .seconds(600)) }
        case 5..<12:
            let command = anyCommand()
            speaker.change { $0.apply(command) }
        default:
            if number(below: 4) == 0 { speaker.faults.append(one(of: SpeakerFault.allCases)) }
            session.send(anyCommand())
        }
        if !speaker.isInReach, number(below: 20) == 0 { speaker.isInReach = true }
        if isBluetoothOff, number(below: 4) == 0 { switchBluetooth(off: false) }
    }

    /// Does what a person does who wants to use the speaker.
    private func stayConnected() {
        if case .searching(_, .noAnswer) = session.state { count(.firstConnectionFailed) }
        if case .lost = session.state {
            count(.lost)
            if number(below: 2) == 0 {
                count(.triedAgain)
                return session.tryAgain()
            }
        }
        session.startSearch()
        session.connect(to: speaker.nearby)
    }

    private func switchBluetooth(off: Bool) {
        guard off != isBluetoothOff else { return }
        isBluetoothOff = off
        let before = session.state
        radio.onEvent?(off ? .blocked(.off) : .ready)
        guard case .blocked = session.state, off else { return }
        count(.blocked)
        if case .reconnecting = before { count(.blockedWhileReconnecting) }
    }

    private func countTry() {
        if case .reconnecting(_, _, let attempt) = session.state { count(.attempt(attempt)) }
    }

    private func count(_ event: Event) { counts[event, default: 0] += 1 }

    private var isConnected: Bool {
        if case .connected = session.state { true } else { false }
    }

    private func number(below limit: Int) -> Int { Int.random(in: 0..<limit, using: &random) }
    private func one<Value>(of values: [Value]) -> Value { values[number(below: values.count)] }

    private func anyCommand() -> SpeakerCommand {
        switch number(below: 4) {
        case 0: .setVolume(Volume(percent: number(below: 101)))
        case 1: .setGain(one(of: Band.allCases), Gain(steps: number(below: 49) - 24))
        case 2: .setEqualizer(one(of: Preset.allCases).equalizer)
        default: .setPlaying(number(below: 2) == 0)
        }
    }
}

/// Passes everything on, and tells when the session asks for a link. That is the moment when a try begins.
@MainActor private final class WatchedFinder: SpeakerFinder {
    var onLink: (() -> Void)?
    private let finder: any SpeakerFinder

    init(_ finder: any SpeakerFinder) {
        self.finder = finder
    }

    var onEvent: (@MainActor (FinderEvent) -> Void)? {
        get { finder.onEvent }
        set { finder.onEvent = newValue }
    }

    func startSearch() { finder.startSearch() }
    func stopSearch() { finder.stopSearch() }

    func link(to speaker: NearbySpeaker) -> any SpeakerLink {
        onLink?()
        return finder.link(to: speaker)
    }
}

/// SplitMix64. The same seed gives the same run again.
private struct SeededRandom: RandomNumberGenerator {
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
