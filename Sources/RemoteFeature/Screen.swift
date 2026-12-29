import SpeakerClient

/// What the phone shows for a state of the session. The views only draw it.
enum Screen: Equatable {
    case message(Message)
    case list([NearbySpeaker], problem: String?)

    init(_ state: SessionState) {
        self = .message(Message(symbol: "", title: "", text: "", actions: []))
    }
}

/// A screen with something to read and something to choose.
struct Message: Equatable {
    let symbol: String
    let title: String
    let text: String
    var isBusy = false
    /// The first one is the one that most people want.
    let actions: [Action]
}

enum Action: String {
    case none = ""
}
