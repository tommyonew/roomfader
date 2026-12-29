import Foundation
import SpeakerProtocol

private let soundPerPercent = Duration.seconds(120)

/// What a speaker does with the commands of its phones and with its own controls.
public struct SpeakerHost<Phone: Hashable & Sendable>: Sendable {
    public private(set) var state = SpeakerState(
        volume: Volume(percent: 30), equalizer: .flat, isPlaying: false, battery: Battery(percent: 100)
    )

    private var acknowledged: [Phone: CommandNumber] = [:]
    private var soundSinceLastPercent = Duration.zero

    public init() {}

    /// A phone counts from 1 on every connection, so its old number could answer a new command.
    public mutating func subscribe(_ phone: Phone) {
        acknowledged[phone] = nil
    }

    public mutating func unsubscribe(_ phone: Phone) {
        acknowledged[phone] = nil
    }

    /// Applies the frame of a command, or refuses it and changes nothing.
    public mutating func receive(_ data: Data, from phone: Phone) throws(FrameError) {
        let frame = try CommandFrame(data: data)
        apply(frame.command)
        acknowledged[phone] = frame.number
    }

    /// The speaker's own controls come in here. They have no number.
    public mutating func apply(_ command: SpeakerCommand) {
        state.apply(command)
        pauseIfEmpty()
    }

    /// The caller measures the sound, because the speaker has no clock.
    public mutating func drainBattery(afterPlayingFor duration: Duration) {
        guard state.isPlaying else { return }
        soundSinceLastPercent += duration
        while soundSinceLastPercent >= soundPerPercent {
            soundSinceLastPercent -= soundPerPercent
            state.battery = Battery(percent: state.battery.percent - 1)
        }
        pauseIfEmpty()
    }

    public mutating func chargeBattery() {
        state.battery = Battery(percent: 100)
        soundSinceLastPercent = .zero
    }

    public func stateFrame(for phone: Phone) -> StateFrame {
        StateFrame(acknowledged: acknowledged[phone], state: state)
    }

    private mutating func pauseIfEmpty() {
        if state.battery.percent == 0 { state.isPlaying = false }
    }
}
