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

    /// The caller measures the sound, because the speaker has no clock. A paused speaker loses nothing,
    /// so report the sound before each command, from a phone or from its own controls: any of them can be a pause.
    public mutating func drainBattery(afterPlayingFor duration: Duration) {
        guard state.isPlaying else { return }
        soundSinceLastPercent += duration
        while soundSinceLastPercent >= soundPerPercent {
            soundSinceLastPercent -= soundPerPercent
            state.battery = Battery(percent: state.battery.percent - 1)
        }
        pauseIfEmpty()
    }

    /// Doesn't start the sound, also when the battery was empty. The speaker must not get loud by surprise.
    public mutating func chargeBattery() {
        state.battery = Battery(percent: 100)
        soundSinceLastPercent = .zero
    }

    /// The whole state, with the number of the last command that was applied for this phone.
    public func stateFrame(for phone: Phone) -> StateFrame {
        StateFrame(acknowledged: acknowledged[phone], state: state)
    }

    private mutating func pauseIfEmpty() {
        if state.battery.percent == 0 { state.isPlaying = false }
    }
}
