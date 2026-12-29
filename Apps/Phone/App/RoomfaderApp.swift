import RemoteFeature
import SpeakerClient
import SpeakerSimulator
import SwiftUI

@main struct RoomfaderApp: App {
    private let session: SpeakerSession

    init() {
        let arguments = LaunchArguments()
        let speaker = SimulatedSpeaker()
        let finder = makeFinder(with: speaker)
        session = SpeakerSession(finder: arguments.rename(finder), clock: arguments.clock)
        arguments.apply(to: speaker, and: finder)
    }

    var body: some Scene {
        WindowGroup { PhoneScreen(session: session) }
    }
}

/// The only place that decides where speakers come from.
@MainActor private func makeFinder(with speaker: SimulatedSpeaker) -> SimulatedFinder {
    SimulatedFinder(speaker: speaker)
}
