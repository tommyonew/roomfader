import SpeakerClient
import SpeakerProtocol

/// The values and controls of one speaker.
struct Remote: Equatable {
    let name: String
    let speaker: SpeakerState
    /// Which of the five tries it is, or nil while the phone is connected.
    let attempt: Int?

    var isLocked: Bool { attempt != nil }

    var status: String {
        attempt.map { "Reconnecting, try \($0) of 5" } ?? "Connected"
    }

    /// Found by its gains, because the speaker doesn't know presets. Nil for a setting of the person's own.
    var preset: Preset? { Preset(speaker.equalizer) }

    var playButton: PlayButton {
        PlayButton(label: "", value: "", symbol: "", command: .setPlaying(speaker.isPlaying))
    }
}

struct PlayButton: Equatable {
    let label: String
    /// What the speaker does now. The label says what the button will do.
    let value: String
    let symbol: String
    let command: SpeakerCommand
}
