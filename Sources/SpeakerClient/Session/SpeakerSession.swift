import Observation
import SpeakerProtocol

/// What the phone shows, with the values that each screen needs.
public enum SessionState: Equatable, Sendable {
    case idle
    /// The failure says why the last attempt brought the person back to the list.
    case searching(found: [NearbySpeaker], failure: ConnectionFailure?)
    case connecting(to: NearbySpeaker)
    case connected(to: NearbySpeaker, showing: SpeakerState)
    /// The last state that the speaker sent, and which of the five tries it is.
    case reconnecting(to: NearbySpeaker, last: SpeakerState, attempt: Int)
    case lost(NearbySpeaker)
    case blocked(BluetoothProblem)
}

public enum ConnectionFailure: Equatable, Sendable {
    case noAnswer
    case linkEnded
    /// One side refused a frame of the other.
    case notUnderstood
}

/// The phone's side: the search, one connection, and connecting again after a drop.
@MainActor @Observable
public final class SpeakerSession {
    public private(set) var state = SessionState.idle

    public init(finder: any SpeakerFinder, clock: any Clock<Duration> = ContinuousClock()) {}

    public func startSearch() {}
    public func stopSearch() {}
    public func connect(to speaker: NearbySpeaker) {}
    public func disconnect() {}
}
