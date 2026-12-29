import SpeakerProtocol

public enum SoundError: Error, Equatable {
    case cannotStart(code: Int)
    case cannotRender(code: Int)
}

/// The sound of the speaker. It follows the state that it is given.
@MainActor public final class SpeakerSound {
    public enum Output: Sendable {
        case loudspeaker
        /// Nothing is heard. `render(frames:)` returns the samples instead.
        case memory
    }

    public static let sampleRate = 48_000

    init(output: Output, loop: [Float]) {}

    public func apply(_ state: SpeakerState) {}

    public func start() throws(SoundError) {}

    public func render(frames: Int) throws(SoundError) -> [Float] {
        Array(repeating: 0, count: frames)
    }
}
