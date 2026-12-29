import Foundation
import SpeakerClient
import SpeakerSimulator

/// Trouble that the interface tests ask for. No other place in the app reads launch arguments.
///
///     -speakerSilent YES          the speaker is in the list, but it never answers
///     -speakerAway 5              the first command ends the link, and the speaker is out of reach for 5 seconds
///     -bluetoothProblem off       also notAllowed and notSupported
@MainActor struct LaunchArguments {
    private let values = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)

    func apply(to speaker: SimulatedSpeaker, and finder: SimulatedFinder) {
    }
}
