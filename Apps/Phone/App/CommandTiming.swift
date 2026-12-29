import Foundation
import SpeakerClient
import SpeakerProtocol

/// Measures on a real iPhone how long a command takes: from its write to the state that names its number.
/// It sends the next one when the answer is there, so no command waits for another.
@MainActor final class CommandTiming {
    private enum Phase { case ready, running, over }

    var send: (SpeakerCommand) -> Void = { _ in }
    var report: (String) -> Void = { _ in }

    private let count: Int
    private let now: () -> Duration
    private var phase = Phase.ready
    private var isSimulated = false
    private var times: [Duration] = []
    private var isWaiting = false
    private var written: (number: CommandNumber, at: Duration)?

    init(count: Int, now: @escaping () -> Duration) {
        self.count = count
        self.now = now
    }

    func linkOpened(toSimulated isSimulated: Bool) { self.isSimulated = isSimulated }

    /// After connecting again, the phone sends nothing by itself. That holds here too, so the measurement is over.
    func linkEnded() {
        if phase == .running { finish() }
    }

    func wrote(_ command: Data) {
        written = (try? CommandFrame(data: command)).map { ($0.number, now()) }
    }

    /// The clock stops before the session gets the state. The session takes commands only after its first one.
    func heard(_ state: Data, passOn: () -> Void = {}) {
        let time = now()
        let frame = try? StateFrame(data: state)
        if phase == .running, let written, written.number == frame?.acknowledged {
            times.append(time - written.at)
            self.written = nil
            isWaiting = false
            if times.count == count { finish() }
        }
        passOn()
        guard frame != nil, phase != .over, !isWaiting else { return }
        phase = .running
        isWaiting = true
        // Quiet, and two values, so that each command changes something.
        send(.setVolume(Volume(percent: 20 + times.count % 2)))
    }

    private func finish() {
        phase = .over
        report(Self.summary(of: times, asked: count, isSimulated: isSimulated))
    }

    /// Says what is missing, and has each time, so that nobody has to believe the median.
    static func summary(of times: [Duration], asked count: Int, isSimulated: Bool) -> String {
        let speaker = isSimulated ? "Simulated speaker, no Bluetooth" : "Speaker over Bluetooth"
        var lines = ["\(speaker): \(times.count) of \(count) commands answered"]
        if times.count < count { lines.append("Then the link ended, and the last command had no answer") }
        let sorted = times.sorted()
        if let slowest = sorted.last {
            let middle = (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
            let slow = sorted[min(sorted.count * 95 / 100, sorted.count - 1)]
            lines.append("Median \(text(middle)) ms, slowest 5 percent from \(text(slow)) ms, "
                + "slowest \(text(slowest)) ms")
            lines.append("In order, in ms: " + times.map(text).joined(separator: " "))
        }
        return lines.joined(separator: "\n")
    }

    private static func text(_ time: Duration) -> String {
        String(format: "%.1f", time / .milliseconds(1))
    }
}

/// Tells the timing what goes over each link, and changes nothing.
final class TimedFinder: SpeakerFinder {
    var onEvent: (@MainActor (FinderEvent) -> Void)? {
        get { finder.onEvent }
        set { finder.onEvent = newValue }
    }
    private let finder: any SpeakerFinder
    private let timing: CommandTiming
    private let simulated: NearbySpeaker.ID

    init(_ finder: any SpeakerFinder, timing: CommandTiming, simulated: NearbySpeaker.ID) {
        self.finder = finder
        self.timing = timing
        self.simulated = simulated
    }

    func startSearch() { finder.startSearch() }
    func stopSearch() { finder.stopSearch() }
    func link(to speaker: NearbySpeaker) -> any SpeakerLink {
        TimedLink(finder.link(to: speaker), timing: timing, isSimulated: speaker.id == simulated)
    }
}

private final class TimedLink: SpeakerLink {
    private let link: any SpeakerLink
    private let timing: CommandTiming
    private let isSimulated: Bool

    init(_ link: any SpeakerLink, timing: CommandTiming, isSimulated: Bool) {
        self.link = link
        self.timing = timing
        self.isSimulated = isSimulated
    }

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {
        timing.linkOpened(toSimulated: isSimulated)
        link.open { [timing] event in
            switch event {
            case .state(let data): timing.heard(data) { onEvent(event) }
            case .ended:
                timing.linkEnded()
                onEvent(event)
            case .writeConfirmed, .writeRefused: onEvent(event)
            }
        }
    }

    func write(_ command: Data) {
        timing.wrote(command)
        link.write(command)
    }

    /// The session closes a link that doesn't answer.
    func close() {
        timing.linkEnded()
        link.close()
    }
}
