import SpeakerProtocol

/// The commands of one connection. A new connection gets a new queue, so nothing old is ever sent.
public struct CommandQueue: Sendable {
    public init(firstState: SpeakerState) {
        shown = firstState
    }

    /// What the screen shows.
    public let shown: SpeakerState

    public var oldestInFlight: CommandNumber? { nil }

    public mutating func add(_ command: SpeakerCommand) {}

    public mutating func takeNext() -> CommandFrame? { nil }

    public mutating func confirmWrite() {}

    public mutating func receive(_ frame: StateFrame) {}
}
