import Foundation
import SpeakerClient
import SpeakerSimulator

/// What the interface tests and the check on a real iPhone ask for. No other place in the app reads launch arguments.
///
///     -speakerSilent YES          the speaker is in the list, but it never answers
///     -speakerAway 5              the first command ends the link, and the speaker is out of reach for 5 seconds
///     -bluetoothProblem off       also notAllowed and notSupported
///     -speakerName "A long name"  the simulated speaker has this name
///     -clockSpeed 4               the waits of the session take a quarter of their time
///     -timeCommands 200           after connecting, sends so many commands and saves how long each took
@MainActor struct LaunchArguments {
    /// A test gives its own.
    var values = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)

    var clock: any Clock<Duration> {
        let speed = (values["clockSpeed"] as? String).flatMap(Int.init) ?? 1
        return speed > 1 ? FastClock(speed: speed) : ContinuousClock()
    }

    var commandsToTime: Int? {
        (values["timeCommands"] as? String).flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
    }

    func rename(_ finder: SimulatedFinder) -> any SpeakerFinder {
        (values["speakerName"] as? String).map { RenamingFinder(finder, name: $0) } ?? finder
    }

    /// The session must be there already, because it listens to the finder.
    func apply(to speaker: SimulatedSpeaker, and finder: SimulatedFinder) {
        if values["speakerSilent"] as? String == "YES" { speaker.isInReach = false }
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

private struct FastClock: Clock {
    let speed: Int
    private let start = ContinuousClock.now

    init(speed: Int) { self.speed = speed }

    var minimumResolution: Duration { ContinuousClock().minimumResolution }
    var now: ContinuousClock.Instant { start + (ContinuousClock.now - start) * speed }

    func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
        try await ContinuousClock().sleep(until: start + (deadline - start) / speed, tolerance: tolerance)
    }
}

private final class RenamingFinder: SpeakerFinder {
    var onEvent: (@MainActor (FinderEvent) -> Void)?
    private let finder: SimulatedFinder
    private let name: String

    init(_ finder: SimulatedFinder, name: String) {
        self.finder = finder
        self.name = name
        finder.onEvent = { [weak self] in self?.passOn($0) }
    }

    func startSearch() { finder.startSearch() }
    func stopSearch() { finder.stopSearch() }
    func link(to speaker: NearbySpeaker) -> any SpeakerLink { finder.link(to: speaker) }

    private func passOn(_ event: FinderEvent) {
        guard case .found(let speakers) = event else { onEvent?(event); return }
        onEvent?(.found(speakers.map { NearbySpeaker(id: $0.id, name: name) }))
    }
}
