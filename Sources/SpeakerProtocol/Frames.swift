import Foundation

public enum FrameError: Error, Equatable {
    case wrongLength(Int)
    case unsupportedVersion(UInt8)
    case unknownCommand(UInt8)
    case valueOutOfRange(UInt8)
}

/// Phone to speaker.
public struct CommandFrame: Equatable, Sendable {
    public let sequence: UInt8
    public let command: SpeakerCommand

    public init(sequence: UInt8, command: SpeakerCommand) {
        self.sequence = sequence
        self.command = command
    }

    public init(data: Data) throws(FrameError) {
        self.init(sequence: 0, command: .setPlaying(false))
    }

    public var data: Data { Data() }
}

/// Speaker to phone.
public struct StateFrame: Equatable, Sendable {
    /// The last sequence that the speaker applied for this phone, or 0.
    public let acknowledged: UInt8
    public let state: SpeakerState

    public init(acknowledged: UInt8, state: SpeakerState) {
        self.acknowledged = acknowledged
        self.state = state
    }

    public init(data: Data) throws(FrameError) {
        self.init(
            acknowledged: 0,
            state: SpeakerState(volume: Volume(percent: 0), equalizer: .flat, isPlaying: false, battery: 0)
        )
    }

    public var data: Data { Data() }
}
