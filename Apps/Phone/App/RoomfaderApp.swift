import RemoteFeature
import Foundation
import SpeakerBluetooth
import SpeakerClient
import SpeakerSimulator
import SwiftUI

@main struct RoomfaderApp: App {
    private let session: SpeakerSession

    init() {
        let arguments = LaunchArguments()
        let speaker = SimulatedSpeaker()
        let finder = makeFinder(with: speaker)
        let timing = arguments.commandsToTime.map { count in
            let start = ContinuousClock.now
            say("Will time \(count) commands on the next connection")
            return CommandTiming(count: count) { ContinuousClock.now - start }
        }
        let renamed = arguments.rename(finder)
        let session = SpeakerSession(
            finder: timing.map { TimedFinder(renamed, timing: $0, simulated: speaker.nearby.id) } ?? renamed,
            clock: arguments.clock
        )
        timing?.send = { [weak session] in session?.send($0) }
        timing?.report = save
        arguments.apply(to: speaker, and: finder)
        self.session = session
    }

    var body: some Scene {
        WindowGroup { PhoneScreen(session: session) }
    }
}

/// The only place that decides where speakers come from. The iOS Simulator has no Bluetooth.
@MainActor private func makeFinder(with speaker: SimulatedSpeaker) -> SimulatedFinder {
    #if targetEnvironment(simulator)
    SimulatedFinder(speaker: speaker)
    #else
    SimulatedFinder(speaker: speaker, radio: BluetoothFinder())
    #endif
}

/// Into the console, and into a file that `xcrun devicectl device copy from` can fetch.
@MainActor private func save(_ report: String) {
    say(report)
    do {
        try Data(report.utf8).write(to: .documentsDirectory.appending(path: "command-times.txt"))
    } catch {
        say("The times are only here, because the file can't be written: \(error)")
    }
}

/// At once, also when the console is a pipe. Otherwise the text waits until there is more of it.
private func say(_ text: String) {
    print(text)
    fflush(nil)
}
