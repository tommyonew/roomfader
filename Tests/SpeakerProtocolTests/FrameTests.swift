import Foundation
import SpeakerProtocol
import Testing

private func number(_ value: UInt8) throws -> CommandNumber {
    try #require(CommandNumber(value))
}

@Suite struct CommandFrameTests {
    /// The bytes are written out, because the other side may be another program.
    static let known: [(SpeakerCommand, [UInt8])] = [
        (.setVolume(Volume(percent: 70)), [1, 9, 1, 70]),
        (.setGain(.treble, Gain(decibels: -3)), [1, 9, 2, 4, 250]),
        (.setEqualizer(Equalizer(bass: 6, lowMid: 0.5, mid: 0, highMid: -0.5, treble: -12)), [1, 9, 3, 12, 1, 0, 255, 232]),
        (.setPlaying(true), [1, 9, 4, 1]),
        (.setPlaying(false), [1, 9, 4, 0]),
        (.setVolume(Volume(percent: 0)), [1, 9, 1, 0]),
        (.setVolume(Volume(percent: 100)), [1, 9, 1, 100]),
        (.setGain(.bass, Gain(decibels: 12)), [1, 9, 2, 0, 24]),
        (.setGain(.lowMid, Gain(decibels: 1)), [1, 9, 2, 1, 2]),
        (.setGain(.mid, Gain(decibels: 1)), [1, 9, 2, 2, 2]),
        (.setGain(.highMid, Gain(decibels: 1)), [1, 9, 2, 3, 2]),
        (.setGain(.bass, Gain(decibels: -12)), [1, 9, 2, 0, 232]),
    ]

    @Test(arguments: known) func hasTheBytesOfTheSpec(command: SpeakerCommand, bytes: [UInt8]) throws {
        #expect(try CommandFrame(number: number(9), command: command).data == Data(bytes))
        #expect(try CommandFrame(data: Data(bytes)) == CommandFrame(number: number(9), command: command))
    }

    @Test(arguments: [
        ([], .wrongLength(0)),
        ([1, 9], .wrongLength(2)),
        ([2, 9, 1, 70], .unsupportedVersion(2)),
        ([1, 9, 77, 0], .unknownCommand(77)),
        ([1, 9, 1], .wrongLength(3)),
        ([1, 9, 1, 70, 0], .wrongLength(5)),
        ([1, 9, 1, 101], .valueOutOfRange(101)),
        ([1, 9, 2, 5, 0], .valueOutOfRange(5)),
        ([1, 9, 2, 0, 25], .valueOutOfRange(25)),
        ([1, 9, 2, 0, 231], .valueOutOfRange(231)),
        ([1, 9, 2, 0, 128], .valueOutOfRange(128)),
        ([1, 9, 3, 0, 0, 0, 0, 128], .valueOutOfRange(128)),
        ([1, 9, 3, 0, 0, 0, 0], .wrongLength(7)),
        ([1, 9, 4, 2], .valueOutOfRange(2)),
        ([1, 0, 4, 1], .valueOutOfRange(0)),
    ] as [([UInt8], FrameError)])
    func refusesWhatItDoesNotKnow(bytes: [UInt8], error: FrameError) {
        #expect(throws: error) { try CommandFrame(data: Data(bytes)) }
    }

    /// Each frame has two faults or more. The first check of SPEC 3.5 names the fault.
    @Test(arguments: [
        ([2, 0], .wrongLength(2)),
        ([0, 0, 0], .unsupportedVersion(0)),
        ([1, 0, 0], .valueOutOfRange(0)),
        ([1, 9, 77], .unknownCommand(77)),
        ([1, 9, 1, 101, 0], .wrongLength(5)),
    ] as [([UInt8], FrameError)])
    func checksInTheOrderOfTheSpec(bytes: [UInt8], error: FrameError) {
        #expect(throws: error) { try CommandFrame(data: Data(bytes)) }
    }

    @Test func readsASliceOfALargerBuffer() throws {
        let buffer = Data([99, 99, 1, 9, 1, 70])
        #expect(try CommandFrame(data: buffer.dropFirst(2)).command == .setVolume(Volume(percent: 70)))
    }
}

@Suite struct StateFrameTests {
    /// The first one is the example of SPEC 3.4. The others hold each end of each value.
    static let known: [(StateFrame, [UInt8])] = [
        (frame(7, 45, Equalizer(bass: 1, treble: -1), true, 88), [1, 7, 1, 45, 88, 2, 0, 0, 0, 254]),
        (frame(255, 0, Equalizer(bass: 1, lowMid: 2, mid: 3, highMid: 4, treble: 5), false, 0), [1, 255, 0, 0, 0, 2, 4, 6, 8, 10]),
        (frame(0, 100, Equalizer(bass: -12, treble: 12), false, 100), [1, 0, 0, 100, 100, 232, 0, 0, 0, 24]),
    ]

    private static func frame(_ number: UInt8, _ volume: Int, _ gains: Equalizer, _ isPlaying: Bool, _ battery: Int) -> StateFrame {
        let state = SpeakerState(
            volume: Volume(percent: volume), equalizer: gains, isPlaying: isPlaying, battery: Battery(percent: battery)
        )
        return StateFrame(acknowledged: CommandNumber(number), state: state)
    }

    @Test(arguments: known) func hasTheBytesOfTheSpec(frame: StateFrame, bytes: [UInt8]) throws {
        #expect(frame.data == Data(bytes))
        #expect(try StateFrame(data: Data(bytes)) == frame)
    }

    @Test(arguments: [
        ([], .wrongLength(0)),
        ([1, 7, 1, 45], .wrongLength(4)),
        ([3, 7, 1, 45], .wrongLength(4)),
        ([1, 7, 1, 45, 88, 0, 0, 0, 0, 0, 0], .wrongLength(11)),
        ([3, 7, 1, 45, 88, 2, 0, 0, 0, 254], .unsupportedVersion(3)),
        ([1, 7, 9, 45, 88, 2, 0, 0, 0, 254], .valueOutOfRange(9)),
        ([1, 7, 1, 200, 88, 2, 0, 0, 0, 254], .valueOutOfRange(200)),
        ([1, 7, 1, 45, 101, 2, 0, 0, 0, 254], .valueOutOfRange(101)),
        ([1, 7, 1, 45, 88, 2, 0, 0, 0, 100], .valueOutOfRange(100)),
        ([1, 7, 1, 45, 88, 128, 0, 0, 0, 0], .valueOutOfRange(128)),
    ] as [([UInt8], FrameError)])
    func refusesWhatItDoesNotKnow(bytes: [UInt8], error: FrameError) {
        #expect(throws: error) { try StateFrame(data: Data(bytes)) }
    }

    /// Each frame has two faults or more, as for the commands.
    @Test(arguments: [
        ([2, 7, 9], .wrongLength(3)),
        ([2, 7, 9, 45, 88, 2, 0, 0, 0, 254], .unsupportedVersion(2)),
    ] as [([UInt8], FrameError)])
    func checksInTheOrderOfTheSpec(bytes: [UInt8], error: FrameError) {
        #expect(throws: error) { try StateFrame(data: Data(bytes)) }
    }

    @Test func readsASliceOfALargerBuffer() throws {
        let (frame, bytes) = Self.known[0]
        #expect(try StateFrame(data: Data([99, 99] + bytes).dropFirst(2)) == frame)
    }

    @Test func zeroMeansThatNothingWasAppliedYet() throws {
        #expect(try StateFrame(data: Data([1, 0, 0, 0, 0, 0, 0, 0, 0, 0])).acknowledged == nil)
        #expect(try StateFrame(data: Data([1, 1, 0, 0, 0, 0, 0, 0, 0, 0])).acknowledged == .first)
    }

    @Test func everyFrameFitsTheSmallestConnection() throws {
        let longest = try CommandFrame(number: number(255), command: .setEqualizer(.flat))
        #expect((1...20).contains(longest.data.count))
        for (frame, _) in Self.known {
            #expect(frame.data.count == 10)
        }
    }
}

/// Changes one byte of a good frame to each of its 256 values. The allowed values are typed in from SPEC 3.
@Suite struct EveryByteTests {
    private static let any: Set<UInt8> = Set(0...255)
    private static let gain: Set<UInt8> = Set(0...24).union(232...255)
    private static let percent: Set<UInt8> = Set(0...100)
    private static let number: Set<UInt8> = Set(1...255)

    @Test(arguments: [
        ([1, 9, 1, 70], [[1], number, [1], percent]),
        ([1, 9, 2, 4, 250], [[1], number, [2], Set(0...4), gain]),
        ([1, 9, 3, 12, 1, 0, 255, 232], [[1], number, [3], gain, gain, gain, gain, gain]),
        ([1, 9, 4, 1], [[1], number, [1, 4], [0, 1]]),
    ] as [([UInt8], [Set<UInt8>])])
    func aCommandTakesOnlyTheValuesOfTheSpec(good: [UInt8], allowed: [Set<UInt8>]) {
        check(good, allowed) { try CommandFrame(data: $0).data }
    }

    @Test func aStateTakesOnlyTheValuesOfTheSpec() {
        let gains = Array(repeating: Self.gain, count: 5)
        check([1, 7, 1, 45, 88, 2, 0, 0, 0, 254], [[1], Self.any, [0, 1], Self.percent, Self.percent] + gains) {
            try StateFrame(data: $0).data
        }
    }

    /// A frame that is taken must also give the same bytes back, so nothing was cut to fit.
    private func check(_ good: [UInt8], _ allowed: [Set<UInt8>], readAndWrite: (Data) throws -> Data) {
        #expect(good.count == allowed.count)
        for (index, values) in allowed.enumerated() {
            for value in UInt8.min ... UInt8.max {
                var bytes = good
                bytes[index] = value
                let answer = try? readAndWrite(Data(bytes))
                #expect(answer == (values.contains(value) ? Data(bytes) : nil), "byte \(index) = \(value)")
            }
        }
    }
}
