import SpeakerAudio
import SpeakerClient
import SpeakerProtocol

/// What the window says about a problem, and what the person can do.
struct Advice: Equatable {
    /// The raw value is the text of the button.
    enum Action: String {
        case tryAgain = "Try again"
        case openSettings = "Open Settings"
    }

    let title: String
    let text: String
    /// Nil when nothing here repairs it.
    var action: Action?
    /// For a report of a bug.
    var code: String?

    init(_ problem: SpeakerProblem) {
        switch problem {
        case .sound(.cannotStart(let number)), .sound(.cannotRender(let number)):
            title = "No sound"
            text = "This Mac can’t play the music now. Check its sound output, then try again. "
                + "The music stays paused until you start it."
            action = .tryAgain
            code = "Code \(number)"
        case .advertising(let number):
            title = "Phones can’t find the speaker"
            text = "The system didn’t make it visible. The controls here still work."
            action = .tryAgain
            code = "Code \(number)"
        case .bluetooth(.off):
            title = "Bluetooth is off"
            text = "No phone can reach the speaker. Turn Bluetooth on in Control Center or in System Settings. "
                + "The speaker then goes on by itself."
        case .bluetooth(.notAllowed):
            title = "Bluetooth is not allowed"
            text = "No phone can reach the speaker. Allow Bluetooth for Roomfader Speaker in System Settings, "
                + "under Privacy & Security."
            action = .openSettings
        case .bluetooth(.notSupported):
            title = "Bluetooth is missing"
            text = "This Mac doesn’t have the Bluetooth that the speaker needs. The controls here still work."
        }
    }
}

extension MacSpeaker {
    var phones: String {
        switch phoneCount {
        case 0: "No phone connected"
        case 1: "1 phone connected"
        default: "\(phoneCount) phones connected"
        }
    }

    var canBeCharged: Bool { state.battery.percent < Battery.range.upperBound }
}

extension String {
    /// The header of CoreBluetooth promises ten bytes for a name, and doesn't say what happens to more.
    /// Only whole characters are kept, because a part of one can't be read.
    var shortenedForAdvertising: String {
        var name = self
        while name.utf8.count > 10 || name.last?.isWhitespace == true { name.removeLast() }
        return name.isEmpty ? "Speaker" : name
    }
}
