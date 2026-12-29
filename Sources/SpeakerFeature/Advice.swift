/// What the window says about a problem, and what the person can do.
struct Advice: Equatable {
    enum Action: String {
        case tryAgain = "Try again"
        case openSettings = "Open Settings"
    }

    let title: String
    let text: String
    var action: Action?
    var code: String?

    init(_ problem: SpeakerProblem) {
        title = ""
        text = ""
    }
}

extension MacSpeaker {
    var phones: String { "" }
    var canBeCharged: Bool { true }
}
