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
    private let frame = StateFrame(
        acknowledged: CommandNumber(7),
        state: SpeakerState(
            volume: Volume(percent: 45), equalizer: Equalizer(bass: 1, treble: -1), isPlaying: true, battery: Battery(percent: 88)
        )
    )
    private let bytes: [UInt8] = [1, 7, 1, 45, 88, 2, 0, 0, 0, 254]

    @Test func hasTheBytesOfTheSpec() throws {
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

    @Test func zeroMeansThatNothingWasAppliedYet() throws {
        let fresh = StateFrame(acknowledged: nil, state: frame.state)
        #expect(fresh.data == Data([1, 0, 1, 45, 88, 2, 0, 0, 0, 254]))
        #expect(try StateFrame(data: fresh.data) == fresh)
    }

    @Test func everyFrameFitsTheSmallestConnection() throws {
        let longest = try CommandFrame(number: number(255), command: .setEqualizer(.flat))
        #expect((1...20).contains(longest.data.count))
        #expect((1...20).contains(frame.data.count))
    }
}
