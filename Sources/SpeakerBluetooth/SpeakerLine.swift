/// Decides which link may use the connection to one speaker. CoreBluetooth can give the same `CBPeripheral`
/// to two links, one after the other, and its callbacks don't say which of them they mean.
///
/// After a real connection, a new link waits for the goodbye, `didDisconnectPeripheral`. The headers promise it,
/// and that nothing follows after it. An attempt that never connected may end in silence, so nobody waits for it.
///
/// One thing is assumed: when a new link opens, no `didConnect` of a cancelled attempt is still on its way.
/// The session waits at least half a second before a new try. If it comes later all the same, one try is lost.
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
        /// A real connection was cancelled. The next link connects after the goodbye.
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
        case .connected(link): stage = .leaving(next: nil)
        case .connecting(link): stage = .free
        // It has waited in vain for a whole try. The next link doesn't wait again.
        case .leaving(next: link):
            stage = .free
            return false
        case .free, .connecting, .connected, .leaving: return false
        }
        lateGoodbyes += 1
        return true
    }

    mutating func connected() -> Step? {
        switch stage {
        case .connecting(let link):
            stage = .connected(link)
            // The callbacks keep their order, so nothing old can come any more.
            lateGoodbyes = 0
            return .begin(link)
        // A cancelled attempt went through, and nobody wants it. Now a goodbye is certain, so the next link waits.
        case .free:
            stage = .leaving(next: nil)
            lateGoodbyes = max(lateGoodbyes, 1)
            return .cancel
        case .connected, .leaving: return nil
        }
    }

    /// A connection is over, or an attempt has failed. While an old goodbye can still come, a failure of the new
    /// attempt looks the same and is taken for it. Then only the time limit of the session ends the try.
    /// The headers call such a failure atypical, and an end that belongs to another link would be worse.
    mutating func goodbye() -> Step? {
        let isLate = lateGoodbyes > 0
        if isLate { lateGoodbyes -= 1 }
        switch stage {
        case .leaving(let next?):
            stage = .connecting(next)
            return .connect
        case .connecting(let link) where !isLate, .connected(let link) where !isLate:
            stage = .free
            return .end(link)
        case .leaving: stage = .free
        case .free, .connecting, .connected: break
        }
        return nil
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
