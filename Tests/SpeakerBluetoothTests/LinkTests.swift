import CoreBluetooth
import SpeakerClient
import Testing
@testable import SpeakerBluetooth

private let state = Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0])
private let volume70 = Data([1, 1, 1, 70])

@MainActor @Suite struct LinkTests {
    private let radio = FakeCentral()
    private let finder: BluetoothFinder
    private let bluetooth = Log<FinderEvent>()
    private let log = Log<LinkEvent>()

    init() {
        finder = BluetoothFinder(radio: radio)
        finder.onEvent = bluetooth.add
        radio.report(.status(.ready))
        _ = bluetooth.new()
    }

    private func open(_ speaker: NearbySpeaker = kitchen, log: Log<LinkEvent>? = nil) -> any SpeakerLink {
        let link = finder.link(to: speaker)
        link.open(onEvent: (log ?? self.log).add)
        return link
    }

    /// Everything until the link is subscribed and has asked for the state.
    private func finishOpening(_ speaker: NearbySpeaker = kitchen) {
        radio.report(.connected(speaker.id))
        radio.report(.news(.services([.speakerService]), from: speaker.id))
        radio.report(.news(.characteristics([.command, .state]), from: speaker.id))
        radio.report(.news(.subscribed(true), from: speaker.id))
        _ = radio.newCalls()
    }

    @Test func connectsSubscribesAndThenReadsOnce() {
        let link = finder.link(to: kitchen)
        #expect(radio.newCalls() == [])
        link.open(onEvent: log.add)
        #expect(radio.newCalls() == [.connect(kitchen.id)])
        radio.report(.connected(kitchen.id))
        #expect(radio.newCalls() == [.carryOut(.findService, kitchen.id)])
        radio.report(.news(.services([.speakerService]), from: kitchen.id))
        #expect(radio.newCalls() == [.carryOut(.findCharacteristics, kitchen.id)])
        radio.report(.news(.characteristics([.state, .command]), from: kitchen.id))
        #expect(radio.newCalls() == [.carryOut(.subscribe, kitchen.id)])
        radio.report(.news(.subscribed(true), from: kitchen.id))
        #expect(radio.newCalls() == [.carryOut(.read, kitchen.id)])
        #expect(log.new() == [])
        radio.report(.news(.value(state), from: kitchen.id))
        #expect(log.new() == [.state(state)])
        #expect(radio.newCalls() == [])
    }

    /// Both arrive in the same callback, and both are whole states.
    @Test func aNotificationAndTheAnswerToTheReadAreBothStates() {
        let link = open()
        finishOpening()
        let louder = Data([1, 0, 0, 40, 100, 0, 0, 0, 0, 0])
        radio.report(.news(.value(state), from: kitchen.id))
        radio.report(.news(.value(louder), from: kitchen.id))
        #expect(log.new() == [.state(state), .state(louder)])
        link.close()
    }

    /// Such a state could still name a number of the connection before.
    @Test func aStateBeforeTheSubscriptionIsNotReported() {
        let link = open()
        radio.report(.connected(kitchen.id))
        radio.report(.news(.value(state), from: kitchen.id))
        #expect(log.new() == [])
        link.close()
    }

    @Test(arguments: 0..<6) func everyFailureOnTheWayEndsTheLinkOnce(step: Int) {
        let link = open()
        let good: [CentralEvent] = [
            .connected(kitchen.id),
            .news(.services([.speakerService]), from: kitchen.id),
            .news(.characteristics([.command, .state]), from: kitchen.id),
            .news(.subscribed(true), from: kitchen.id),
        ]
        let bad: [(after: Int, event: CentralEvent)] = [
            (1, .news(.services([]), from: kitchen.id)),
            (2, .news(.characteristics([.command]), from: kitchen.id)),
            (2, .news(.characteristics([.state]), from: kitchen.id)),
            (3, .news(.subscribed(false), from: kitchen.id)),
            (4, .news(.value(nil), from: kitchen.id)),
            (4, .news(.servicesRemoved([.speakerService]), from: kitchen.id)),
        ]
        good.prefix(bad[step].after).forEach(radio.report)
        _ = radio.newCalls()
        #expect(log.new() == [])
        radio.report(bad[step].event)
        #expect(log.new() == [.ended])
        #expect(radio.newCalls() == [.cancel(kitchen.id)])
        link.close()
        #expect(radio.newCalls() == [])
        #expect(log.new() == [])
    }

    @Test func anAttemptThatFailsAndADropEndTheLinkWithoutACancel() {
        let first = open()
        _ = radio.newCalls()
        radio.report(.goodbye(kitchen.id))
        #expect(log.new() == [.ended])
        first.close()

        let second = open()
        finishOpening()
        radio.report(.goodbye(kitchen.id))
        #expect(log.new() == [.ended])
        second.close()
        #expect(radio.newCalls() == [])
    }

    @Test func aServiceOfSomebodyElseMayGo() {
        let link = open()
        finishOpening()
        radio.report(.news(.servicesRemoved([CBUUID(string: "180F")]), from: kitchen.id))
        #expect(log.new() == [])
        link.close()
    }

    /// Only an ATT error comes from the speaker. Any other one means that the connection is broken.
    @Test func everyWriteGetsExactlyOneAnswer() {
        let link = open()
        finishOpening()
        let answers: [((any Error)?, LinkEvent)] = [
            (nil, .writeConfirmed),
            (CBATTError(.requestNotSupported), .writeRefused),
            (NSError(domain: CBATTErrorDomain, code: 0x80), .writeRefused),
            (nil, .writeConfirmed),
            (CBError(.notConnected), .ended),
        ]
        for (error, event) in answers {
            link.write(volume70)
            #expect(radio.newCalls() == [.carryOut(.write(volume70), kitchen.id)])
            #expect(log.new() == [])
            radio.report(.news(.written(error), from: kitchen.id))
            #expect(log.new() == [event])
        }
    }

    @Test func aWriteWhileTheLinkOpensIsRefusedAndNotKept() {
        let link = open()
        radio.report(.connected(kitchen.id))
        _ = radio.newCalls()
        link.write(volume70)
        #expect(log.new() == [.writeRefused])
        #expect(radio.newCalls() == [])
        link.close()
    }

    @Test func aClosedLinkIsSilentAndWritesNothing() {
        let link = open()
        finishOpening()
        link.close()
        #expect(radio.newCalls() == [.cancel(kitchen.id)])
        link.write(volume70)
        radio.report(.news(.value(state), from: kitchen.id))
        radio.report(.news(.written(nil), from: kitchen.id))
        radio.report(.goodbye(kitchen.id))
        link.close()
        #expect(log.new() == [])
        #expect(radio.newCalls() == [])
    }

    /// The same peripheral for both links, and everything that the old one still sends comes late.
    @Test func nothingOfTheOldConnectionReachesTheNewLink() {
        let old = open()
        finishOpening()
        old.write(volume70)
        old.close()
        _ = radio.newCalls()

        radio.saysDisconnected = false
        let newLog = Log<LinkEvent>()
        let new = open(log: newLog)
        #expect(radio.newCalls() == [])
        radio.report(.news(.value(state), from: kitchen.id))
        radio.report(.news(.written(CBError(.peripheralDisconnected)), from: kitchen.id))
        radio.report(.news(.servicesRemoved([.speakerService]), from: kitchen.id))
        radio.report(.goodbye(kitchen.id))
        #expect(radio.newCalls() == [.connect(kitchen.id)])
        #expect(newLog.new() == [])

        finishOpening()
        old.close()
        old.write(volume70)
        #expect(radio.newCalls() == [])
        radio.report(.news(.value(state), from: kitchen.id))
        #expect(newLog.new() == [.state(state)])
        #expect(log.new() == [])
        new.close()
    }

    @Test func aGoodbyeAfterTheNewAttemptDoesNotEndIt() {
        open().close()
        let newLog = Log<LinkEvent>()
        let new = open(log: newLog)
        #expect(radio.newCalls() == [.connect(kitchen.id), .cancel(kitchen.id), .connect(kitchen.id)])
        radio.report(.goodbye(kitchen.id))
        #expect(newLog.new() == [])
        #expect(radio.newCalls() == [])
        new.close()
    }

    @Test func twoSpeakersDoNotMix() {
        let link = open()
        finishOpening()
        radio.report(.news(.value(state), from: bath.id))
        radio.report(.connected(bath.id))
        radio.report(.goodbye(bath.id))
        #expect(log.new() == [])
        #expect(radio.newCalls() == [])
        link.close()
    }

    @Test func aSpeakerThatNobodyKnowsEndsTheLinkWhenItIsOpened() {
        radio.known = []
        let link = finder.link(to: kitchen)
        #expect(log.new() == [])
        link.open(onEvent: log.add)
        #expect(log.new() == [.ended])
        #expect(radio.newCalls() == [])
        link.close()
    }

    /// After a reset, the finder is silent, so only the link can say that it is dead.
    @Test(arguments: [true, false]) func aResetEndsTheOpenLink(wasConnected: Bool) {
        let link = open()
        if wasConnected { finishOpening() }
        _ = radio.newCalls()
        radio.report(.status(.unclear))
        #expect(log.new() == [.ended])
        #expect(bluetooth.new() == [])
        link.write(volume70)
        link.close()
        _ = open()
        #expect(log.new() == [.ended])
        #expect(radio.newCalls() == [])
    }

    @Test func aResetEndsAWaitingLinkToo() {
        open().close()
        radio.saysDisconnected = false
        let waiting = open()
        _ = radio.newCalls()
        radio.report(.status(.unclear))
        #expect(log.new() == [.ended])
        waiting.close()
        #expect(radio.newCalls() == [])
    }

    /// The session closes its link when it hears that Bluetooth is off. The radio must not be called then,
    /// and an end that comes first would look like a failed attempt.
    @Test func bluetoothIsReportedOffBeforeTheLinkEnds() {
        let link = open()
        finishOpening()
        finder.onEvent = { [bluetooth, log] event in
            #expect(log.new() == [])
            bluetooth.add(event)
            link.close()
        }
        radio.report(.status(.blocked(.off)))
        #expect(bluetooth.new() == [.blocked(.off)])
        #expect(log.new() == [])
        #expect(radio.newCalls() == [])
    }

    @Test func afterBluetoothWasOffANewLinkConnectsAtOnce() {
        let old = open()
        finishOpening()
        radio.report(.status(.blocked(.off)))
        old.close()
        radio.report(.status(.ready))
        _ = log.new()
        radio.saysDisconnected = false
        let new = open()
        #expect(radio.newCalls() == [.connect(kitchen.id)])
        radio.report(.goodbye(kitchen.id))
        #expect(log.new() == [])
        new.close()
    }
}
