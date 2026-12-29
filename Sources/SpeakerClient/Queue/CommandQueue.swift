import SpeakerProtocol

/// The commands of one connection. A new connection gets a new queue, so nothing old is ever sent.
public struct CommandQueue: Sendable {
    /// One less than there are numbers. A state can still name every unanswered command and the last
    /// answered one, so a new command must not get any of these numbers.
    private static let unansweredLimit = 254

    private var lastState: SpeakerState
    private var unanswered: [CommandFrame] = []
    private var waiting: [SpeakerCommand] = []
    private var nextNumber = CommandNumber.first
    private var numberBeingWritten: CommandNumber?

    public init(firstState: SpeakerState) {
        lastState = firstState
    }

    /// What the screen shows: the last state, with the commands on top that it doesn't contain yet.
    public var shown: SpeakerState {
        lastState.applying(unanswered.map(\.command) + waiting)
    }

    /// The oldest command that the speaker has not answered, or whose write it has not confirmed.
    /// The answer may arrive before the confirmation. If only the answer counted, a confirmation
    /// that never comes would stop the queue for ever, and no time limit would notice it.
    public var oldestInFlight: CommandNumber? {
        unanswered.first?.number ?? numberBeingWritten
    }

    /// Puts a command at the end of the line, or in the place of a waiting one for the same control.
    /// All bands at once replace each single one that waits, because they set it too.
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

    /// The next command to write, or nil while a write is under way, nothing waits or no number is free.
    public mutating func takeNext() -> CommandFrame? {
        guard numberBeingWritten == nil, !waiting.isEmpty, unanswered.count < Self.unansweredLimit else { return nil }
        let frame = CommandFrame(number: nextNumber, command: waiting.removeFirst())
        unanswered.append(frame)
        numberBeingWritten = nextNumber
        nextNumber = nextNumber.next
        return frame
    }

    /// The write is through, so the next one may go. The command stays unanswered until a state names it.
    public mutating func confirmWrite() {
        numberBeingWritten = nil
    }

    /// The state replaces the last one. It answers the command that it names and everything sent before it.
    public mutating func receive(_ frame: StateFrame) {
        lastState = frame.state
        if let answered = unanswered.firstIndex(where: { $0.number == frame.acknowledged }) {
            unanswered.removeSubrange(...answered)
        }
    }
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
