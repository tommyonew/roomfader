/// Decides which link may use the connection to one speaker. CoreBluetooth can give the same `CBPeripheral`
/// to two links, one after the other, and its callbacks don't say which of them they mean.
///
/// So a new link waits until the old connection is over. The headers promise that nothing follows after the
/// goodbye, `didDisconnectPeripheral`. They don't promise a goodbye for an attempt that never connected.
struct SpeakerLine<Link: Equatable> {
    enum Step: Equatable {
        case connect, cancel
        /// The link is connected now, or it is over.
        case begin(Link), end(Link)
    }

    private enum Stage {
        case free
        case connecting(Link)
        case connected(Link)
        /// The old connection was cancelled. The next link connects after the goodbye.
        case leaving(next: Link?)
    }

    private var stage = Stage.free
    /// How many old connections can still send their goodbye. None of them may end the link that uses the line by then.
    private var lateGoodbyes = 0

    /// The only link that may hear something about services, writes and states.
    var connectedLink: Link? {
        if case .connected(let link) = stage { link } else { nil }
    }

    /// The link before it is closed by now. True if this one may connect at once.
    /// `isOver` is what the system says about the old connection.
    mutating func open(_ link: Link, isOver: Bool) -> Bool {
        if case .leaving = stage, !isOver {
            stage = .leaving(next: link)
            return false
        }
        stage = .connecting(link)
        return true
    }

    /// True if there is a connection or an attempt to cancel.
    mutating func close(_ link: Link) -> Bool {
        switch stage {
        case .connecting(link), .connected(link):
            stage = .leaving(next: nil)
            lateGoodbyes += 1
            return true
        // It has waited in vain. The goodbye may never come, so the next link doesn't wait for it again.
        case .leaving(next: link):
            stage = .free
            return false
        case .free, .connecting, .connected, .leaving: return false
        }
    }

    /// A cancelled attempt can still go through, but it belongs to nobody.
    mutating func connected() -> Step? {
        guard case .connecting(let link) = stage else { return nil }
        stage = .connected(link)
        // The callbacks keep their order, so nothing old can come any more.
        lateGoodbyes = 0
        return .begin(link)
    }

    /// A connection is over, or an attempt has failed. While an old goodbye can still come, a failure of the new
    /// attempt looks the same and is taken for it. Then the time limit of the session ends the try, so it is late,
    /// but no link ever hears of an end that was not its own. The headers call such a failure atypical.
    mutating func goodbye() -> Step? {
        let isLate = lateGoodbyes > 0
        if isLate { lateGoodbyes -= 1 }
        switch stage {
        case .connecting(let link) where !isLate, .connected(let link) where !isLate:
            stage = .free
            return .end(link)
        case .leaving(let next?) where lateGoodbyes == 0:
            stage = .connecting(next)
            return .connect
        case .leaving(nil) where lateGoodbyes == 0:
            stage = .free
            return nil
        case .free, .connecting, .connected, .leaving: return nil
        }
    }

    /// Bluetooth can't be used any more, so every connection is dead. Returns the link that must hear it.
    mutating func cut() -> Link? {
        defer { stage = .free }
        switch stage {
        case .free: return nil
        case .leaving(let next): return next
        case .connecting(let link), .connected(let link):
            lateGoodbyes += 1
            return link
        }
    }
}
