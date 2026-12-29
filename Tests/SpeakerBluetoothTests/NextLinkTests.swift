import CoreBluetooth
import SpeakerClient
import Testing
@testable import SpeakerBluetooth

private let state = Data([1, 0, 0, 30, 100, 0, 0, 0, 0, 0])
private let volume70 = Data([1, 1, 1, 70])

/// Links to the same speaker, one after the other. They share the peripheral, and the old one is not over yet.
@MainActor @Suite struct NextLinkTests {
    private let radio = FakeCentral()
    private let finder: BluetoothFinder
    private let log = Log<LinkEvent>()

    init() {
        finder = BluetoothFinder(radio: radio)
        radio.report(.status(.ready))
    }

    private func open(log: Log<LinkEvent>? = nil) -> any SpeakerLink {
        let link = finder.link(to: kitchen)
        link.open(onEvent: (log ?? self.log).add)
        return link
    }

    /// The same peripheral for both links, and everything that the old one still sends comes late.
    @Test func nothingOfTheOldConnectionReachesTheNewLink() {
        let old = open()
        radio.finishOpening()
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

        radio.finishOpening()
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

    /// The order that the random run found: two links are closed quickly, and both goodbyes are still on the way.
    /// The second one must not end the third link either.
    @Test func twoLateGoodbyesDoNotEndTheThirdLink() {
        open().close()
        open().close()
        let newLog = Log<LinkEvent>()
        let new = open(log: newLog)
        _ = radio.newCalls()
        radio.report(.goodbye(kitchen.id))
        radio.report(.goodbye(kitchen.id))
        #expect(newLog.new() == [])
        #expect(radio.newCalls() == [])
        radio.report(.connected(kitchen.id))
        #expect(radio.newCalls() == [.carryOut(.findService, kitchen.id)])
        radio.report(.goodbye(kitchen.id))
        #expect(newLog.new() == [.ended])
        new.close()
    }

    /// The price of the rule above, on purpose: the old attempt never said goodbye, and the new one fails at once.
    /// The link stays silent, and only the session closes it, after eight seconds. The try after that is a real one.
    @Test func aFailureInThePlaceOfAMissingGoodbyeIsLeftToTheSession() {
        open().close()
        let second = open()
        radio.report(.goodbye(kitchen.id))
        #expect(log.new() == [])
        second.close()
        _ = radio.newCalls()
        _ = open()
        #expect(radio.newCalls() == [.connect(kitchen.id)])
        radio.finishOpening()
        radio.report(.news(.value(state), from: kitchen.id))
        #expect(log.new() == [.state(state)])
    }

    /// The attempt went through although it was cancelled. Without this, the connection would stay open for nobody.
    @Test func aConnectionThatNobodyWantsIsCancelled() {
        open().close()
        _ = radio.newCalls()
        radio.report(.connected(kitchen.id))
        #expect(radio.newCalls() == [.cancel(kitchen.id)])
        #expect(log.new() == [])
    }

    @Test func aConnectionThatIsReportedAfterAResetIsLeftAlone() {
        _ = open()
        radio.report(.status(.unclear))
        _ = radio.newCalls()
        radio.report(.connected(kitchen.id))
        #expect(radio.newCalls() == [])
    }

    /// The session doesn't do this today, but the end must leave everything ready for it.
    @Test func theNextLinkCanBeOpenedInsideTheEndOfTheOldOne() {
        let newLog = Log<LinkEvent>()
        let old = finder.link(to: kitchen)
        old.open { [finder] _ in finder.link(to: kitchen).open(onEvent: newLog.add) }
        radio.finishOpening()
        radio.saysDisconnected = false
        radio.report(.news(.servicesRemoved([.speakerService]), from: kitchen.id))
        #expect(radio.newCalls() == [.cancel(kitchen.id)])
        radio.report(.goodbye(kitchen.id))
        #expect(radio.newCalls() == [.connect(kitchen.id)])
        #expect(newLog.new() == [])
    }

    @Test func aResetEndsAWaitingLinkToo() {
        let old = open()
        radio.finishOpening()
        old.close()
        radio.saysDisconnected = false
        let waiting = open()
        _ = radio.newCalls()
        radio.report(.status(.unclear))
        #expect(log.new() == [.ended])
        waiting.close()
        #expect(radio.newCalls() == [])
    }
}
