import SpeakerClient
import SpeakerProtocol

struct Remote: Equatable {
    let name: String
    let speaker: SpeakerState
    let attempt: Int?

    var isLocked: Bool { false }
    var status: String { "" }
    var preset: Preset? { nil }
    var playOrPause: SpeakerCommand { .setPlaying(speaker.isPlaying) }
}

extension SpeakerState {
    static let nothing = SpeakerState(
        volume: Volume(percent: 0), equalizer: .flat, isPlaying: false, battery: Battery(percent: 0)
    )
}
