import SpeakerClient

/// What the phone shows for a state of the session. The views only draw it.
enum Screen: Equatable {
    case message(Message)
    case list([NearbySpeaker], problem: String?)
    case remote(Remote)

    init(_ state: SessionState) {
        self = switch state {
        case .idle: .message(.welcome)
        case .searching(let found, let failure): .list(found, problem: failure?.reason)
        case .connecting(let speaker): .message(.connecting(to: speaker.name))
        case .connected(let speaker, let shown): .remote(Remote(name: speaker.name, speaker: shown, attempt: nil))
        case .reconnecting(let speaker, let last, let attempt):
            .remote(Remote(name: speaker.name, speaker: last, attempt: attempt))
        case .lost(let speaker): .message(.lost(speaker.name))
        case .blocked(let problem): .message(.blocked(problem))
        }
    }

    /// A screen with a new name starts at its top. One that only changes its values stays where it is.
    var id: String {
        switch self {
        case .message(let message): message.title
        case .list: "list"
        case .remote: "remote"
        }
    }
}
