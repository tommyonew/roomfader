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
