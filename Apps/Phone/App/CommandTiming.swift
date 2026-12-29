import Foundation
import SpeakerClient
import SpeakerProtocol

/// Measures on a real iPhone how long a command takes: from its write to the state that names its number.
/// It sends the next one when the answer is there, so no command waits for another.
@MainActor final class CommandTiming {
    var send: (SpeakerCommand) -> Void = { _ in }
    var report: (String) -> Void = { _ in }

    private let count: Int
    private let now: () -> Duration
    private var times: [Duration] = []
    private var isUnderWay = false
    private var written: (number: CommandNumber, at: Duration)?

    init(count: Int, now: @escaping () -> Duration) {
        self.count = count
        self.now = now
    }

    /// What was under way is lost with the old link.
    func linkOpened() {
        isUnderWay = false
        written = nil
    }

    func wrote(_ command: Data) {
        written = (try? CommandFrame(data: command)).map { ($0.number, now()) }
    }

    /// The clock stops before the session gets the state. The session takes commands only after its first one.
    func heard(_ state: Data, passOn: () -> Void = {}) {
        let time = now()
        if let written, written.number == (try? StateFrame(data: state))?.acknowledged {
            times.append(time - written.at)
            linkOpened()
            if times.count == count { report(Self.summary(of: times)) }
        }
        passOn()
        guard !isUnderWay, times.count < count else { return }
        isUnderWay = true
        // Quiet, and two values, so that each command changes something.
        send(.setVolume(Volume(percent: 20 + times.count % 2)))
    }

    /// Each time is there too, so that nobody has to believe the median.
    static func summary(of times: [Duration]) -> String {
        let sorted = times.sorted()
        guard let slowest = sorted.last else { return "no commands" }
        let middle = (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        let slow = sorted[min(sorted.count * 95 / 100, sorted.count - 1)]
        return "\(times.count) commands: median \(text(middle)) ms, slowest 5 percent from \(text(slow)) ms, "
            + "slowest \(text(slowest)) ms\nIn order, in ms: " + times.map(text).joined(separator: " ")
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

    init(_ finder: any SpeakerFinder, timing: CommandTiming) {
        self.finder = finder
        self.timing = timing
    }

    func startSearch() { finder.startSearch() }
    func stopSearch() { finder.stopSearch() }
    func link(to speaker: NearbySpeaker) -> any SpeakerLink { TimedLink(finder.link(to: speaker), timing: timing) }
}

private final class TimedLink: SpeakerLink {
    private let link: any SpeakerLink
    private let timing: CommandTiming

    init(_ link: any SpeakerLink, timing: CommandTiming) {
        self.link = link
        self.timing = timing
    }

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {
        timing.linkOpened()
        link.open { [timing] event in
            if case .state(let data) = event { timing.heard(data) { onEvent(event) } } else { onEvent(event) }
        }
    }

    func write(_ command: Data) {
        timing.wrote(command)
        link.write(command)
    }

    func close() { link.close() }
}
