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

    /// The session must be there already, because it listens to the finder.
    func apply(to speaker: SimulatedSpeaker, and finder: SimulatedFinder) {
        if values["speakerSilent"] != nil { speaker.isInReach = false }
        if let seconds = (values["speakerAway"] as? String).flatMap(Double.init) {
            speaker.faults = [.linkDrops]
            Task { await stayAway(speaker, for: .seconds(seconds)) }
        }
        switch values["bluetoothProblem"] as? String {
        case "off": finder.onEvent?(.blocked(.off))
        case "notAllowed": finder.onEvent?(.blocked(.notAllowed))
        case "notSupported": finder.onEvent?(.blocked(.notSupported))
        default: break
        }
    }

    /// The fault is gone from the list as soon as it hits the first command.
    private func stayAway(_ speaker: SimulatedSpeaker, for time: Duration) async {
        while !speaker.faults.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
        speaker.isInReach = false
        try? await Task.sleep(for: time)
        speaker.isInReach = true
    }
}
