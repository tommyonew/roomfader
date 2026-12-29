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

    private let finder: any SpeakerFinder
    private let clock: any Clock<Duration>
    @ObservationIgnored private var found: [NearbySpeaker] = []
    @ObservationIgnored private var connection: Connection?

    public init(finder: any SpeakerFinder, clock: any Clock<Duration> = ContinuousClock()) {
        self.finder = finder
        self.clock = clock
        finder.onEvent = { [weak self] in self?.receive($0) }
    }

    public func startSearch() {
        guard state == .idle else { return }
        found = []
        search()
    }

    /// Does nothing after the search, because a list that disappears must not end the connection.
    public func stopSearch() {
        guard case .searching = state else { return }
        disconnect()
    }

    /// Only from the list, so a double tap connects once.
    public func connect(to speaker: NearbySpeaker) {
        guard case .searching = state else { return }
        finder.stopSearch()
        state = .connecting(to: speaker)
        open(speaker)
    }

    /// Ends whatever is under way. Nothing starts again until the person wants it.
    public func disconnect() {
        stopEverything()
        state = .idle
    }

    public func tryAgain() {}

    private func search(after failure: ConnectionFailure? = nil) {
        state = .searching(found: found, failure: failure)
        finder.startSearch()
    }

    private func open(_ speaker: NearbySpeaker) {
        let new = Connection(link: finder.link(to: speaker), clock: clock) { [weak self] in
            self?.receive($0, from: speaker)
        }
        connection = new
        new.open()
    }

    private func stopEverything() {
        finder.stopSearch()
        connection?.close()
        connection = nil
    }

    private func receive(_ event: FinderEvent) {
        guard case .found(let speakers) = event, case .searching(_, let failure) = state else { return }
        found = speakers
        state = .searching(found: speakers, failure: failure)
    }

    private func receive(_ report: Connection.Report, from speaker: NearbySpeaker) {
        switch report {
        case .shows(let shown):
            state = .connected(to: speaker, showing: shown)
        case .ended(let failure):
            connection = nil
            search(after: failure)
        }
    }
}
