import SpeakerProtocol
import Testing
@testable import SpeakerFeature

/// Two minutes of sound cost one percent, so 100 percent are 12,000 seconds.
@MainActor @Suite(.timeLimit(.minutes(1))) struct BatteryTests {
    private let bench = Bench()

    init() { bench.open() }

    private var battery: Int { bench.speaker.state.battery.percent }

    /// Any control of the Mac reports the sound until now. This one changes nothing else.
    private func touchAControl() { bench.speaker.apply(.setVolume(bench.speaker.state.volume)) }

    @Test func runsDownAndTellsThePhonesWhileNobodyTouchesAControl() async {
        // The report comes every second. From an odd moment on, a longer wait would be too late for the 120th.
        await bench.clock.advance(by: .seconds(1))
        bench.speaker.apply(.setPlaying(true))
        _ = bench.radio.newStates(for: red)
        await bench.clock.advance(by: .seconds(119))
        #expect(battery == 100)
        #expect(bench.radio.newStates(for: red) == [])
        await bench.clock.advance(by: .seconds(1))
        #expect(battery == 99)
        #expect(bench.radio.newStates(for: red) == [[1, 0, 1, 30, 99, 0, 0, 0, 0, 0]])
    }

    @Test func pausesWhenTheBatteryIsEmpty() async throws {
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(11_998))
        await bench.clock.advance(by: .seconds(1))
        #expect(battery == 1)
        #expect(try await bench.loudness() == 0.018)
        _ = (bench.radio.newStates(for: red), bench.radio.newStates(for: blue))
        await bench.clock.advance(by: .seconds(1))
        #expect(bench.radio.newStates(for: red) == [[1, 0, 0, 30, 0, 0, 0, 0, 0, 0]])
        #expect(bench.radio.newStates(for: blue) == [[1, 0, 0, 30, 0, 0, 0, 0, 0, 0]])
        #expect(try await bench.loudness() == 0)

        bench.radio.write([1, 9, 4, 1])
        #expect(bench.radio.newStates(for: red) == [[1, 9, 0, 30, 0, 0, 0, 0, 0, 0]])
        bench.speaker.apply(.setPlaying(true))
        #expect(!bench.speaker.state.isPlaying)
        #expect(try await bench.loudness() == 0)
    }

    /// The pause is long, and the regular report never gets a turn.
    @Test(arguments: [true, false])
    func aPauseLosesNoSecondBeforeItAndCountsNoneOfItsOwn(isByPhone: Bool) {
        func setPlaying(_ isPlaying: Bool) {
            if isByPhone {
                bench.radio.write([1, 9, 4, isPlaying ? 1 : 0])
            } else {
                bench.speaker.apply(.setPlaying(isPlaying))
            }
        }
        setPlaying(true)
        bench.clock.jump(by: .seconds(70))
        setPlaying(false)
        bench.clock.jump(by: .seconds(1000))
        setPlaying(true)
        bench.clock.jump(by: .seconds(49))
        touchAControl()
        #expect(battery == 100)
        bench.clock.jump(by: .seconds(1))
        touchAControl()
        #expect(battery == 99)
    }

    /// Phones, the Mac and the regular report take turns. The test counts the seconds of sound itself.
    @Test(arguments: 1...10)
    func noSecondIsCountedTwiceOrLost(seed: UInt64) async {
        var random = SeededRandom(seed: seed)
        var isPlaying = false
        var played = 0
        for step in 1...100 {
            let seconds = Int.random(in: 1...30, using: &random)
            if Bool.random(using: &random) {
                bench.clock.jump(by: .seconds(seconds))
            } else {
                await bench.clock.advance(by: .seconds(seconds))
            }
            if isPlaying { played += seconds }
            let other: UInt8 = isPlaying ? 0 : 1
            switch Int.random(in: 0..<4, using: &random) {
            case 0: bench.radio.write([1, 9, 4, other])
            case 1: bench.radio.write([1, 9, 1, 40], [1, 10, 4, other], from: blue)
            case 2: bench.speaker.apply(.setPlaying(!isPlaying))
            default: isPlaying.toggle()
            }
            isPlaying.toggle()
            #expect(bench.speaker.state.isPlaying == isPlaying, "seed \(seed), step \(step)")
            touchAControl()
            #expect(battery == 100 - played / 120, "seed \(seed), step \(step)")
        }
        #expect(played > 240, "seed \(seed) hardly played")
    }

    @Test func theTimeStandsStillWhileTheMacSleeps() {
        #expect(MacSpeaker.clock is SuspendingClock)
    }

    @Test func chargingAnEmptySpeakerStartsNoMusic() async throws {
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(12_000))
        bench.speaker.charge()
        #expect(bench.radio.newStates(for: red).last == [1, 0, 0, 30, 100, 0, 0, 0, 0, 0])
        #expect(try await bench.loudness() == 0)
        bench.radio.write([1, 9, 4, 1])
        #expect(try await bench.loudness() == 0.018)
    }

    /// The seconds before the charge were part of a percent that is now full again.
    @Test func chargingWhilePlayingBeginsANewPercent() {
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(230))
        bench.speaker.charge()
        #expect(battery == 100)
        #expect(bench.speaker.state.isPlaying)
        bench.clock.jump(by: .seconds(119))
        touchAControl()
        #expect(battery == 100)
        bench.clock.jump(by: .seconds(1))
        touchAControl()
        #expect(battery == 99)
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
