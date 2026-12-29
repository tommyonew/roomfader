import Foundation
import SpeakerHost
import SpeakerProtocol
import Testing

private enum Phone {
    case red, blue, green
}

private func number(_ value: UInt8) throws -> CommandNumber {
    try #require(CommandNumber(value))
}

@Suite struct CommandTests {
    @Test func startsQuietAndPaused() {
        let host = SpeakerHost<Phone>()
        #expect(host.state.volume == Volume(percent: 30))
        #expect(host.state.equalizer == .flat)
        #expect(!host.state.isPlaying)
        #expect(host.state.battery == Battery(percent: 100))
        #expect(host.stateFrame(for: .red).data == Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0]))
    }

    /// The bytes are typed in from the tables of SPEC 3.1 and 3.2. The last two show that the
    /// number is the last one, not the highest.
    @Test func answersACommandWithItsNumber() throws {
        var host = SpeakerHost<Phone>()
        let steps: [(command: [UInt8], state: [UInt8])] = [
            ([1, 9, 1, 70], [1, 9, 0, 70, 100, 0, 0, 0, 0, 0]),
            ([1, 10, 2, 4, 250], [1, 10, 0, 70, 100, 0, 0, 0, 0, 250]),
            ([1, 11, 3, 12, 1, 0, 255, 232], [1, 11, 0, 70, 100, 12, 1, 0, 255, 232]),
            ([1, 255, 4, 1], [1, 255, 1, 70, 100, 12, 1, 0, 255, 232]),
            ([1, 1, 4, 0], [1, 1, 0, 70, 100, 12, 1, 0, 255, 232]),
        ]
        for step in steps {
            try host.receive(Data(step.command), from: .red)
            #expect(host.stateFrame(for: .red).data == Data(step.state))
        }
    }

    @Test func eachPhoneGetsItsOwnNumber() throws {
        var host = SpeakerHost<Phone>()
        try host.receive(Data([1, 9, 1, 70]), from: .red)
        try host.receive(Data([1, 200, 4, 1]), from: .blue)

        #expect(try host.stateFrame(for: .red).acknowledged == number(9))
        #expect(try host.stateFrame(for: .blue).acknowledged == number(200))
        #expect(host.stateFrame(for: .green).acknowledged == nil)

        let both = SpeakerState(
            volume: Volume(percent: 70), equalizer: .flat, isPlaying: true, battery: Battery(percent: 100)
        )
        for phone in [Phone.red, .blue, .green] {
            #expect(host.stateFrame(for: phone).state == both)
        }
    }

    @Test func itsOwnControlsChangeTheStateAndNoNumber() throws {
        var host = SpeakerHost<Phone>()
        try host.receive(Data([1, 9, 1, 70]), from: .red)
        host.apply(.setVolume(Volume(percent: 20)))
        host.apply(.setGain(.bass, Gain(decibels: 6)))
        host.apply(.setPlaying(true))

        #expect(host.stateFrame(for: .red).data == Data([1, 9, 1, 20, 100, 12, 0, 0, 0, 0]))
        #expect(host.stateFrame(for: .blue).data == Data([1, 0, 1, 20, 100, 12, 0, 0, 0, 0]))
    }

    /// Every frame has the number 200, except the one whose number is the fault.
    @Test(arguments: [
        ([1, 200], .wrongLength(2)),
        ([2, 200, 1, 70], .unsupportedVersion(2)),
        ([1, 0, 1, 70], .valueOutOfRange(0)),
        ([1, 200, 5, 70], .unknownCommand(5)),
        ([1, 200, 1, 70, 0], .wrongLength(5)),
        ([1, 200, 1, 101], .valueOutOfRange(101)),
        ([1, 200, 2, 5, 0], .valueOutOfRange(5)),
        ([1, 200, 2, 0, 25], .valueOutOfRange(25)),
        ([1, 200, 3, 2, 2, 2, 2, 128], .valueOutOfRange(128)),
        ([1, 200, 4, 2], .valueOutOfRange(2)),
    ] as [([UInt8], FrameError)])
    func aRefusedFrameChangesNothing(bytes: [UInt8], error: FrameError) throws {
        var host = SpeakerHost<Phone>()
        try host.receive(Data([1, 9, 1, 40]), from: .red)
        try host.receive(Data([1, 10, 4, 1]), from: .red)

        #expect(throws: error) { try host.receive(Data(bytes), from: .red) }
        #expect(throws: error) { try host.receive(Data(bytes), from: .blue) }
        #expect(host.stateFrame(for: .red).data == Data([1, 10, 1, 40, 100, 0, 0, 0, 0, 0]))
        #expect(host.stateFrame(for: .blue).data == Data([1, 0, 1, 40, 100, 0, 0, 0, 0, 0]))
    }
}

@Suite struct SubscriptionTests {
    /// After connecting again, a phone counts from 1. An old number would answer its new commands.
    @Test func forgetsTheNumberWhenAPhoneSubscribesAgain() throws {
        var host = SpeakerHost<Phone>()
        host.subscribe(.red)
        host.subscribe(.blue)
        try host.receive(Data([1, 9, 1, 70]), from: .red)
        try host.receive(Data([1, 200, 4, 1]), from: .blue)

        host.subscribe(.red)
        #expect(host.stateFrame(for: .red).data == Data([1, 0, 1, 70, 100, 0, 0, 0, 0, 0]))
        #expect(host.stateFrame(for: .blue).data == Data([1, 200, 1, 70, 100, 0, 0, 0, 0, 0]))

        try host.receive(Data([1, 1, 1, 60]), from: .red)
        #expect(host.stateFrame(for: .red).data == Data([1, 1, 1, 60, 100, 0, 0, 0, 0, 0]))
    }

    @Test func forgetsTheNumberWhenAPhoneUnsubscribes() throws {
        var host = SpeakerHost<Phone>()
        host.subscribe(.red)
        host.subscribe(.blue)
        try host.receive(Data([1, 9, 1, 70]), from: .red)
        try host.receive(Data([1, 200, 4, 1]), from: .blue)

        host.unsubscribe(.red)
        #expect(host.stateFrame(for: .red).data == Data([1, 0, 1, 70, 100, 0, 0, 0, 0, 0]))
        #expect(host.stateFrame(for: .blue).data == Data([1, 200, 1, 70, 100, 0, 0, 0, 0, 0]))
    }

    /// A phone can write a command and read the state without a subscription.
    @Test func aPhoneThatNeverSubscribedIsAnsweredToo() throws {
        var host = SpeakerHost<Phone>()
        try host.receive(Data([1, 9, 1, 70]), from: .red)
        #expect(host.stateFrame(for: .red).data == Data([1, 9, 0, 70, 100, 0, 0, 0, 0, 0]))

        host.subscribe(.red)
        #expect(host.stateFrame(for: .red).data == Data([1, 0, 0, 70, 100, 0, 0, 0, 0, 0]))
    }
}
