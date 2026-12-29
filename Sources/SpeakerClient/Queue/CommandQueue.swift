import SpeakerProtocol

/// The commands of one connection. A new connection gets a new queue, so nothing old is ever sent.
public struct CommandQueue: Sendable {
    private var waiting: [SpeakerCommand] = []
    private var nextNumber = CommandNumber.first
    private var isWriting = false

    public init(firstState: SpeakerState) {
        shown = firstState
    }

    /// What the screen shows.
    public let shown: SpeakerState

    public var oldestInFlight: CommandNumber? { nil }

    /// Puts a command at the end of the line, or in the place of a waiting one for the same control.
    public mutating func add(_ command: SpeakerCommand) {
        if command.control == .allBands {
            waiting.removeAll { $0.control.isOneBand }
        }
        if let place = waiting.firstIndex(where: { $0.control == command.control }) {
            waiting[place] = command
        } else {
            waiting.append(command)
        }
    }

    /// The next command to write, or nil while a write is under way or nothing waits.
    public mutating func takeNext() -> CommandFrame? {
        guard !isWriting, !waiting.isEmpty else { return nil }
        let frame = CommandFrame(number: nextNumber, command: waiting.removeFirst())
        nextNumber = nextNumber.next
        isWriting = true
        return frame
    }

    public mutating func confirmWrite() {
        isWriting = false
    }

    public mutating func receive(_ frame: StateFrame) {}
}

private enum Control: Equatable {
    case volume, band(Band), allBands, playing

    var isOneBand: Bool {
        if case .band = self { true } else { false }
    }
}

private extension SpeakerCommand {
    var control: Control {
        switch self {
        case .setVolume: .volume
        case .setGain(let band, _): .band(band)
        case .setEqualizer: .allBands
        case .setPlaying: .playing
        }
    }
}
