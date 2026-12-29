import SpeakerClient

/// A screen with something to read and something to choose.
struct Message: Equatable {
    let symbol: String
    let title: String
    let text: String
    var isBusy = false
    let actions: [Action]
}

/// The raw value is the text of the button.
enum Action: String {
    case findSpeakers = "Find speakers"
    case cancel = "Cancel"
    case tryAgain = "Try again"
    case chooseAnother = "Choose another speaker"
    case openSettings = "Open Settings"
    case back = "Back"

    /// The way forward. A button that only leads back stays quiet.
    var isMain: Bool { [.findSpeakers, .tryAgain, .openSettings].contains(self) }
}

extension Message {
    static let welcome = Message(
        symbol: "slider.vertical.3", title: "Roomfader",
        text: "Your speaker, from anywhere in the room.", actions: [.findSpeakers]
    )

    static func connecting(to name: String) -> Message {
        Message(
            symbol: "hifispeaker", title: "Connecting to \(name)",
            text: "This takes a few seconds at most.", isBusy: true, actions: [.cancel]
        )
    }

    static func lost(_ name: String) -> Message {
        Message(
            symbol: "antenna.radiowaves.left.and.right.slash", title: "Can’t reach \(name)",
            text: "It may be switched off or too far away.", actions: [.tryAgain, .chooseAnother]
        )
    }

    static func blocked(_ problem: BluetoothProblem) -> Message {
        let (title, text) = switch problem {
        case .off:
            ("Bluetooth is off", "Turn it on in Control Center or in Settings. Roomfader then goes on by itself.")
        case .notAllowed:
            ("Bluetooth is not allowed",
             "Roomfader needs it to reach a speaker. Allow Bluetooth for Roomfader in Settings.")
        case .notSupported:
            ("Bluetooth is missing",
             "This device doesn’t have the Bluetooth that Roomfader needs. Use another iPhone.")
        }
        return Message(
            symbol: "exclamationmark.triangle", title: title, text: text,
            actions: problem == .notAllowed ? [.openSettings, .back] : [.back]
        )
    }
}

extension ConnectionFailure {
    var reason: String {
        switch self {
        case .noAnswer: "The speaker didn’t answer. Move closer and choose it again."
        case .linkEnded: "The connection ended too early. Choose the speaker again."
        case .notUnderstood:
            "This app and the speaker don’t understand each other. One of them may need an update."
        }
    }
}
