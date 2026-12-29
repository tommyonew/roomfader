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

private let waitBeforeEachTry: [Duration] = [.milliseconds(500), .seconds(1), .seconds(2), .seconds(4), .seconds(8)]

/// The phone's side: the search, one connection, and connecting again after a drop.
@MainActor @Observable
public final class SpeakerSession {
    public private(set) var state = SessionState.idle

    private let finder: any SpeakerFinder
    private let clock: any Clock<Duration>
    @ObservationIgnored private var bluetoothProblem: BluetoothProblem?
    @ObservationIgnored private var found: [NearbySpeaker] = []
    @ObservationIgnored private var connection: Connection?
    @ObservationIgnored private var waitForNextTry: Task<Void, Never>?
    /// The speaker to come back to, with the last state that it sent. Nil until a connection was there.
    @ObservationIgnored private var lastContact: (speaker: NearbySpeaker, state: SpeakerState)?

    public init(finder: any SpeakerFinder, clock: any Clock<Duration> = ContinuousClock()) {
        self.finder = finder
        self.clock = clock
        finder.onEvent = { [weak self] in self?.receive($0) }
    }

    /// From the start, or to choose another speaker when one is lost.
    public func startSearch() {
        switch state {
        case .idle, .lost:
            found = []
            lastContact = nil
            comeBack()
        case .searching, .connecting, .connected, .reconnecting, .blocked: break
        }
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
        lastContact = nil
        state = .idle
    }

    /// Starts the five tries from the beginning when the speaker is lost.
    public func tryAgain() {
        guard case .lost = state else { return }
        comeBack()
    }

    /// Without a connection the controls are locked, so a command is not kept for later.
    public func send(_ command: SpeakerCommand) {
        guard case .connected = state else { return }
        connection?.send(command)
    }

    /// Returns to the speaker of the last contact, or to the list when there was none yet.
    private func comeBack(attempt: Int = 1, after failure: ConnectionFailure? = nil) {
        if let bluetoothProblem { return state = .blocked(bluetoothProblem) }
        guard let (speaker, last) = lastContact else {
            state = .searching(found: found, failure: failure)
            return finder.startSearch()
        }
        guard attempt <= waitBeforeEachTry.count else { return state = .lost(speaker) }
        state = .reconnecting(to: speaker, last: last, attempt: attempt)
        waitForNextTry = clock.after(waitBeforeEachTry[attempt - 1]) { [weak self] in self?.open(speaker) }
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
        waitForNextTry?.cancel()
        connection?.close()
        connection = nil
    }

    private func receive(_ event: FinderEvent) {
        switch event {
        case .found(let speakers):
            guard case .searching(_, let failure) = state else { return }
            found = speakers
            state = .searching(found: speakers, failure: failure)
        case .blocked(let problem):
            bluetoothProblem = problem
            stopWhatNeedsBluetooth()
        case .ready:
            bluetoothProblem = nil
            guard case .blocked = state else { return }
            comeBack()
        }
    }

    /// The speakers that were found are gone too, because the system forgets them when Bluetooth goes off.
    private func stopWhatNeedsBluetooth() {
        switch state {
        case .idle, .lost: break
        case .searching, .connecting, .connected, .reconnecting, .blocked:
            stopEverything()
            found = []
            comeBack()
        }
    }

    private func receive(_ report: Connection.Report, from speaker: NearbySpeaker) {
        switch report {
        case .shows(let shown, let received):
            lastContact = (speaker, received)
            state = .connected(to: speaker, showing: shown)
        case .ended(let failure):
            connection = nil
            if case .reconnecting(_, _, let attempt) = state {
                comeBack(attempt: attempt + 1)
            } else {
                comeBack(after: failure)
            }
        }
    }
}
