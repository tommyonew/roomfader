import Testing
@testable import SpeakerBluetooth

private enum Link {
    case old, new, next
}

/// A reference, because `#expect` can't call a method that changes a value.
private final class TestLine {
    private var line = SpeakerLine<Link>()

    var connectedLink: Link? { line.connectedLink }
    func open(_ link: Link, isOver: Bool) -> Bool { line.open(link, isOver: isOver) }
    func close(_ link: Link) -> Bool { line.close(link) }
    func connected() -> SpeakerLine<Link>.Step? { line.connected() }
    func goodbye() -> SpeakerLine<Link>.Step? { line.goodbye() }
    func cut() -> Link? { line.cut() }
}

/// The callbacks of CoreBluetooth name only the peripheral, and two links to one speaker can share it.
/// These tests check who gets a callback. In which order a real radio sends them, they can't show.
@Suite struct SpeakerLineTests {
    private let line = TestLine()

    @Test func aLinkConnectsAtOnceWhenNobodyWasThere() {
        #expect(line.open(.new, isOver: true))
        #expect(line.connectedLink == nil)
        #expect(line.connected() == .begin(.new))
        #expect(line.connectedLink == .new)
    }

    @Test func aDropEndsTheLinkOnce() {
        _ = line.open(.new, isOver: true)
        _ = line.connected()
        #expect(line.goodbye() == .end(.new))
        #expect(line.connectedLink == nil)
        #expect(line.goodbye() == nil)
        #expect(!line.close(.new))
    }

    @Test func anAttemptThatFailsEndsTheLink() {
        _ = line.open(.new, isOver: true)
        #expect(line.goodbye() == .end(.new))
        #expect(line.open(.next, isOver: true))
    }

    @Test(arguments: [true, false])
    func aClosedLinkIsCancelledOnceAndHearsNothingMore(wasConnected: Bool) {
        _ = line.open(.old, isOver: true)
        if wasConnected { _ = line.connected() }
        #expect(line.close(.old))
        #expect(!line.close(.old))
        #expect(line.connectedLink == nil)
        #expect(line.connected() == nil)
        #expect(line.goodbye() == nil)
    }

    @Test(arguments: [true, false])
    func aNewLinkWaitsUntilTheOldConnectionIsOver(wasConnected: Bool) {
        _ = line.open(.old, isOver: true)
        if wasConnected { _ = line.connected() }
        _ = line.close(.old)
        #expect(!line.open(.new, isOver: false))
        #expect(line.connectedLink == nil)

        #expect(line.goodbye() == .connect)
        #expect(line.connectedLink == nil)
        #expect(line.connected() == .begin(.new))
        #expect(line.goodbye() == .end(.new))
    }

    /// The attempt went through just before it was cancelled, and its callback was already on the way.
    @Test func aLateConnectionOfTheOldLinkIsNotTheOneOfTheNewLink() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: false)
        #expect(line.connected() == nil)
        #expect(line.connectedLink == nil)
        #expect(line.goodbye() == .connect)
        #expect(line.connected() == .begin(.new))
    }

    /// The system can say that the peripheral is disconnected before its callback has come.
    @Test func aLateGoodbyeDoesNotEndTheNewLink() {
        _ = line.open(.old, isOver: true)
        _ = line.connected()
        _ = line.close(.old)
        #expect(line.open(.new, isOver: true))
        #expect(line.goodbye() == nil)
        #expect(line.connected() == .begin(.new))
        #expect(line.goodbye() == .end(.new))
    }

    @Test func onlyOneGoodbyeIsLate() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: true)
        #expect(line.goodbye() == nil)
        #expect(line.goodbye() == .end(.new))
    }

    /// Found by the random run: two links were closed quickly, and both goodbyes were still on the way.
    @Test func everyLateGoodbyeIsKeptAwayFromTheNewLink() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: true)
        _ = line.close(.new)
        #expect(line.open(.next, isOver: true))
        #expect(line.goodbye() == nil)
        #expect(line.goodbye() == nil)
        #expect(line.goodbye() == .end(.next))
    }

    @Test func aWaitingLinkWaitsForEveryLateGoodbye() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: true)
        _ = line.close(.new)
        #expect(!line.open(.next, isOver: false))
        #expect(line.goodbye() == nil)
        #expect(line.connected() == nil)
        #expect(line.goodbye() == .connect)
        #expect(line.connected() == .begin(.next))
        #expect(line.goodbye() == .end(.next))
    }

    /// The first goodbye comes while nobody waits. The connection of the second link is still not over.
    @Test func anEmptyLineIsNotFreeAfterTheFirstOfTwoGoodbyes() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: true)
        _ = line.close(.new)
        #expect(line.goodbye() == nil)
        #expect(!line.open(.next, isOver: false))
        #expect(line.goodbye() == .connect)
    }

    /// The headers don't promise a goodbye for an attempt that never connected. When the new link is connected,
    /// the old goodbye can't come any more, because the callbacks keep their order.
    @Test func aGoodbyeThatNeverCameHidesNoDrop() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: true)
        #expect(line.connected() == .begin(.new))
        #expect(line.goodbye() == .end(.new))
    }

    /// Otherwise one missing callback would keep the speaker out of reach for ever.
    @Test func aLinkThatWaitedInVainIsTheOnlyOneThatWaits() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        #expect(!line.open(.new, isOver: false))
        #expect(!line.close(.new))
        #expect(line.open(.next, isOver: false))
        #expect(line.goodbye() == nil)
        #expect(line.connected() == .begin(.next))
    }

    @Test func theOldLinkCannotCloseTheNewOne() {
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: false)
        #expect(!line.close(.old))
        #expect(line.goodbye() == .connect)
        #expect(!line.close(.old))
        #expect(line.connected() == .begin(.new))
        #expect(!line.close(.old))
        #expect(line.connectedLink == .new)
        #expect(line.close(.new))
    }

    @Test(arguments: [true, false])
    func withoutBluetoothTheLinkIsNamedOnceAndNothingIsCancelled(wasConnected: Bool) {
        _ = line.open(.old, isOver: true)
        if wasConnected { _ = line.connected() }
        #expect(line.cut() == .old)
        #expect(line.cut() == nil)
        #expect(line.connectedLink == nil)
        #expect(!line.close(.old))

        #expect(line.open(.new, isOver: false))
        #expect(line.goodbye() == nil)
        #expect(line.connected() == .begin(.new))
    }

    @Test func withoutBluetoothAWaitingLinkIsNamedToo() {
        #expect(line.cut() == nil)
        _ = line.open(.old, isOver: true)
        _ = line.close(.old)
        _ = line.open(.new, isOver: false)
        #expect(line.cut() == .new)
        #expect(line.goodbye() == nil)
        #expect(line.open(.next, isOver: false))
    }

    /// Nobody was there when Bluetooth went off, so the first goodbye after it is a real one.
    @Test func withoutAConnectionNoGoodbyeIsExpected() {
        #expect(line.cut() == nil)
        _ = line.open(.new, isOver: true)
        #expect(line.goodbye() == .end(.new))
    }
}
