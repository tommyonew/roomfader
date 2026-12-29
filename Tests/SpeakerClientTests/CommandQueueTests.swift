import SpeakerClient
import SpeakerProtocol
import Testing

private let quiet = SpeakerState(volume: Volume(percent: 30), equalizer: .flat, isPlaying: false, battery: Battery(percent: 100))

private func volume(_ percent: Int) -> SpeakerCommand { .setVolume(Volume(percent: percent)) }
private func gain(_ band: Band, _ decibels: Double) -> SpeakerCommand { .setGain(band, Gain(decibels: decibels)) }
private func preset(_ preset: Preset) -> SpeakerCommand { .setEqualizer(preset.equalizer) }

private func frame(_ number: UInt8, _ command: SpeakerCommand) throws -> CommandFrame {
    CommandFrame(number: try #require(CommandNumber(number)), command: command)
}

/// A state from the speaker. The number 0 answers nothing.
private func received(_ number: UInt8, volume: Int, _ gains: Equalizer = Equalizer(mid: 2), isPlaying: Bool = false) -> StateFrame {
    let state = SpeakerState(
        volume: Volume(percent: volume), equalizer: gains, isPlaying: isPlaying, battery: Battery(percent: 88)
    )
    return StateFrame(acknowledged: CommandNumber(number), state: state)
}

/// Adds the commands and writes them, so that they are sent, confirmed and not answered.
private func send(_ commands: SpeakerCommand..., on queue: inout CommandQueue) {
    for command in commands {
        queue.add(command)
        #expect(queue.takeNext()?.command == command)
        queue.confirmWrite()
    }
}

/// Everything that waits, in the order in which it is written. It stops by itself if the queue never ends.
private func writeAll(_ queue: inout CommandQueue) -> [SpeakerCommand] {
    var written: [SpeakerCommand] = []
    while written.count < 20, let frame = queue.takeNext() {
        written.append(frame.command)
        queue.confirmWrite()
    }
    return written
}

@Suite struct SendingTests {
    @Test func sendsOneAtATime() throws {
        var queue = CommandQueue(firstState: quiet)
        #expect(queue.takeNext() == nil)

        queue.add(volume(41))
        queue.add(.setPlaying(true))
        #expect(try queue.takeNext() == frame(1, volume(41)))
        #expect(queue.takeNext() == nil)

        queue.confirmWrite()
        #expect(try queue.takeNext() == frame(2, .setPlaying(true)))
        #expect(queue.takeNext() == nil)

        queue.confirmWrite()
        #expect(queue.takeNext() == nil)
    }

    @Test(arguments: [
        (volume(41), volume(60)),
        (gain(.bass, 3), gain(.bass, 6)),
        (gain(.treble, 3), gain(.treble, 0)),
        (preset(.warm), preset(.night)),
        (.setPlaying(true), .setPlaying(false)),
    ])
    func keepsOnlyTheNewestValueOfAControl(old: SpeakerCommand, new: SpeakerCommand) {
        var queue = CommandQueue(firstState: quiet)
        queue.add(old)
        queue.add(new)
        #expect(writeAll(&queue) == [new])
    }

    @Test func aNewValueTakesThePlaceOfTheOldOne() {
        var queue = CommandQueue(firstState: quiet)
        queue.add(volume(41))
        queue.add(.setPlaying(true))
        queue.add(volume(60))
        #expect(writeAll(&queue) == [volume(60), .setPlaying(true)])
    }

    @Test func differentControlsDoNotReplaceEachOther() {
        let commands = [
            volume(41), gain(.bass, 1), gain(.lowMid, 2), gain(.mid, 3), gain(.highMid, 4), gain(.treble, 5), .setPlaying(true),
        ]
        var queue = CommandQueue(firstState: quiet)
        commands.forEach { queue.add($0) }
        #expect(writeAll(&queue) == commands)
    }

    @Test func aPresetReplacesTheBandsThatWait() {
        var queue = CommandQueue(firstState: quiet)
        queue.add(gain(.bass, 3))
        queue.add(volume(41))
        queue.add(gain(.treble, 2))
        queue.add(.setPlaying(true))
        queue.add(preset(.warm))
        #expect(writeAll(&queue) == [volume(41), .setPlaying(true), preset(.warm)])
    }

    @Test func aBandAfterAPresetStaysBehindIt() {
        var queue = CommandQueue(firstState: quiet)
        queue.add(preset(.warm))
        queue.add(.setPlaying(true))
        queue.add(gain(.bass, 6))
        queue.add(gain(.bass, 5))
        #expect(writeAll(&queue) == [preset(.warm), .setPlaying(true), gain(.bass, 5)])
    }

    @Test func aSecondPresetAlsoRemovesTheBandsBehindTheFirst() {
        var queue = CommandQueue(firstState: quiet)
        queue.add(preset(.warm))
        queue.add(gain(.bass, 6))
        queue.add(.setPlaying(true))
        queue.add(preset(.night))
        #expect(writeAll(&queue) == [preset(.night), .setPlaying(true)])
    }

    /// Every command is answered at once, as on a quiet link.
    @Test func theNumberAfter255Is1() throws {
        var queue = CommandQueue(firstState: quiet)
        for number in Array(1...255) + [1, 2] as [UInt8] {
            queue.add(volume(41))
            #expect(try queue.takeNext() == frame(number, volume(41)))
            queue.confirmWrite()
            queue.receive(StateFrame(acknowledged: CommandNumber(number), state: quiet))
        }
    }
}

@Suite struct AnswerTests {
    @Test func showsTheFirstStateUntilSomethingChanges() {
        let queue = CommandQueue(firstState: quiet)
        #expect(queue.shown == quiet)
        #expect(queue.oldestInFlight == nil)
    }

    /// The speaker's own knob went to 25 after both commands. Only the waiting line makes room for a preset.
    @Test func aPresetLeavesUnansweredCommandsAlone() {
        var queue = CommandQueue(firstState: quiet)
        send(volume(41), gain(.bass, 6), on: &queue)
        queue.add(preset(.warm))
        queue.receive(received(2, volume: 25))
        #expect(queue.shown.volume == Volume(percent: 25))
    }

    @Test func showsUnansweredAndWaitingCommandsOnTop() {
        var queue = CommandQueue(firstState: quiet)
        send(volume(41), preset(.warm), gain(.bass, 6), on: &queue)
        queue.add(volume(60))
        queue.add(gain(.treble, 3))
        queue.add(.setPlaying(true))

        var expected = quiet
        expected.volume = Volume(percent: 60)
        expected.equalizer = Equalizer(bass: 6, lowMid: 2.5, mid: 0, highMid: -1.5, treble: 3)
        expected.isPlaying = true
        #expect(queue.shown == expected)

        queue.receive(received(0, volume: 20))
        expected.battery = Battery(percent: 88)
        #expect(queue.shown == expected)
    }

    @Test func showsWaitingCommandsInTheOrderOfTheLine() {
        var queue = CommandQueue(firstState: quiet)
        queue.add(preset(.night))
        queue.add(gain(.bass, 1))
        #expect(queue.shown.equalizer == Equalizer(bass: 1, lowMid: -1, mid: 1, highMid: 0, treble: -3))
    }

    /// The example of SPEC 4. The volume is 30 and the finger drags to 60.
    @Test func anOldStateDoesNotMoveTheSliderBack() throws {
        var queue = CommandQueue(firstState: quiet)
        #expect(queue.shown.volume.percent == 30)
        queue.add(volume(41))
        #expect(try queue.takeNext() == frame(1, volume(41)))
        queue.add(volume(60))
        queue.confirmWrite()
        #expect(try queue.takeNext() == frame(2, volume(60)))
        queue.confirmWrite()

        queue.receive(received(1, volume: 41))
        #expect(queue.shown.volume.percent == 60)

        queue.receive(received(2, volume: 60))
        #expect(queue.shown.volume.percent == 60)
        queue.receive(received(2, volume: 25))
        #expect(queue.shown.volume.percent == 25)
    }

    @Test func anAnswerClearsEverythingBeforeIt() {
        var queue = CommandQueue(firstState: quiet)
        send(volume(41), .setPlaying(true), gain(.bass, 6), gain(.treble, 3), on: &queue)
        #expect(queue.oldestInFlight?.value == 1)

        queue.receive(received(3, volume: 25))
        #expect(queue.shown == received(0, volume: 25, Equalizer(mid: 2, treble: 3)).state)
        #expect(queue.oldestInFlight?.value == 4)

        queue.receive(received(4, volume: 25))
        #expect(queue.shown == received(0, volume: 25).state)
        #expect(queue.oldestInFlight == nil)
    }

    /// 1 was answered before, 4 is the number that the waiting command gets later.
    @Test(arguments: [0, 1, 4, 200] as [UInt8]) func anUnknownNumberAnswersNothing(number: UInt8) throws {
        var queue = CommandQueue(firstState: quiet)
        send(volume(41), on: &queue)
        queue.receive(received(1, volume: 41))
        send(volume(50), .setPlaying(true), on: &queue)
        queue.add(gain(.bass, 6))

        queue.receive(received(number, volume: 25))
        #expect(queue.shown == received(0, volume: 50, Equalizer(bass: 6, mid: 2), isPlaying: true).state)
        #expect(queue.oldestInFlight?.value == 2)
        #expect(try queue.takeNext() == frame(4, gain(.bass, 6)))
        #expect(queue.oldestInFlight?.value == 2)
    }
}

/// The radio may deliver the answer to a command before the confirmation of its write.
@Suite struct EarlyAnswerTests {
    @Test func anEarlyAnswerDoesNotStartTheNextWrite() throws {
        var queue = CommandQueue(firstState: quiet)
        queue.add(volume(41))
        #expect(try queue.takeNext() == frame(1, volume(41)))
        queue.add(volume(60))

        queue.receive(received(1, volume: 41))
        #expect(queue.takeNext() == nil)
        #expect(queue.shown.volume.percent == 60)

        queue.confirmWrite()
        #expect(try queue.takeNext() == frame(2, volume(60)))
        #expect(queue.takeNext() == nil)
        queue.confirmWrite()
        #expect(queue.takeNext() == nil)
    }

    /// Without this, a lost confirmation would stop the queue for ever, and no limit would notice it.
    @Test func aWriteStaysInFlightUntilItIsConfirmed() {
        var queue = CommandQueue(firstState: quiet)
        send(volume(41), on: &queue)
        queue.add(.setPlaying(true))
        #expect(queue.takeNext() != nil)
        #expect(queue.oldestInFlight?.value == 1)

        queue.receive(received(2, volume: 25, isPlaying: true))
        #expect(queue.shown == received(0, volume: 25, isPlaying: true).state)
        #expect(queue.oldestInFlight?.value == 2)

        queue.confirmWrite()
        #expect(queue.oldestInFlight == nil)
    }

    @Test func aConfirmationWithoutAWriteChangesNothing() throws {
        var queue = CommandQueue(firstState: quiet)
        queue.confirmWrite()
        queue.add(volume(41))
        queue.add(.setPlaying(true))
        #expect(try queue.takeNext() == frame(1, volume(41)))
        #expect(queue.takeNext() == nil)
    }
}

/// More than 255 commands on one connection.
@Suite struct NumberTests {
    @Test func anAnswerReachesBackAcrossTheStartOfTheNumbers() {
        var queue = CommandQueue(firstState: quiet)
        for _ in 1...253 { send(volume(41), on: &queue) }
        queue.receive(received(253, volume: 41))
        send(volume(50), .setPlaying(true), gain(.bass, 6), gain(.treble, 3), on: &queue)
        #expect(queue.oldestInFlight?.value == 254)

        queue.receive(received(1, volume: 25))
        #expect(queue.shown == received(0, volume: 25, Equalizer(mid: 2, treble: 3)).state)
        #expect(queue.oldestInFlight?.value == 2)
    }

    /// The speaker names its last answer again whenever something changes on its side. Here that is 1,
    /// and 2 to 255 are on their way. A new command with the number 1 would look answered at once.
    @Test func aNumberIsNotUsedAgainWhileAStateCanStillNameIt() throws {
        var queue = CommandQueue(firstState: quiet)
        send(.setPlaying(true), on: &queue)
        queue.receive(received(1, volume: 30, isPlaying: true))
        for _ in 2...255 { send(volume(41), on: &queue) }
        queue.add(volume(60))
        #expect(queue.takeNext() == nil)

        queue.receive(received(1, volume: 25, isPlaying: true))
        #expect(queue.shown.volume.percent == 60)
        #expect(queue.oldestInFlight?.value == 2)
        #expect(queue.takeNext() == nil)

        queue.receive(received(2, volume: 41, isPlaying: true))
        #expect(try queue.takeNext() == frame(1, volume(60)))
        #expect(queue.oldestInFlight?.value == 3)
    }
}
