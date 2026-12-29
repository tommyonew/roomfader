import Foundation
import SpeakerClient
import SpeakerHost
import SpeakerProtocol

/// What can go wrong with one write.
public enum SpeakerFault: CaseIterable, Sendable {
    /// The speaker applies the command, but the link ends before it can say so.
    case linkDrops
    /// The command is not applied.
    case writeRefused
    case confirmationLost
    case answerLost
    /// The answer takes a second. The states behind it are merged, so that only the newest one arrives.
    case answerSlow
}

/// A speaker in memory, without a radio. It says nothing about whether Bluetooth works.
@MainActor public final class SimulatedSpeaker {
    public let nearby = NearbySpeaker(id: UUID(), name: "Simulated speaker")
    /// Each fault hits one write, in this order.
    public var faults: [SpeakerFault] = []
    /// Out of reach, the link ends and an attempt hangs. It goes on when the speaker is back.
    public var isInReach = true {
        didSet { isInReach ? link?.connect() : link?.drop() }
    }

    fileprivate let clock: any Clock<Duration>
    fileprivate var host = SpeakerHost<UUID>()
    fileprivate weak var link: SimulatedLink?

    public init(clock: any Clock<Duration> = ContinuousClock()) {
        self.clock = clock
    }

    public var state: SpeakerState { host.state }

    /// A change on the speaker itself, by its own controls or its battery.
    public func change(_ change: (inout SpeakerHost<UUID>) -> Void) {
        change(&host)
        link?.sendState()
    }

    /// Ends the link once. The speaker stays in reach, so the phone comes back by itself.
    public func dropLink() {
        link?.drop()
    }
}

@MainActor final class SimulatedLink: SpeakerLink {
    private static let travelTime = Duration.milliseconds(30)
    private static let slowTime = Duration.seconds(1)
    /// The same on every link, as a real phone is. So only subscribing makes the speaker forget the old number.
    private static let phone = UUID()

    private let speaker: SimulatedSpeaker
    /// Nil before the link opens and after it is closed.
    private var onEvent: (@MainActor (LinkEvent) -> Void)?
    private var isSubscribed = false
    private var isStateUnderWay = false
    private var isNewerStateWaiting = false

    init(to speaker: SimulatedSpeaker) {
        self.speaker = speaker
    }

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {
        self.onEvent = onEvent
        speaker.link = self
        connect()
    }

    func connect() {
        after(Self.travelTime) { link in
            guard link.speaker.isInReach, !link.isSubscribed else { return }
            link.isSubscribed = true
            link.speaker.host.subscribe(Self.phone)
            link.sendState()
        }
    }

    func write(_ command: Data) {
        let fault = speaker.faults.isEmpty ? nil : speaker.faults.removeFirst()
        guard fault != .writeRefused, (try? speaker.host.receive(command, from: Self.phone)) != nil else {
            return after(Self.travelTime) { $0.onEvent?(.writeRefused) }
        }
        if fault == .linkDrops { return after(Self.travelTime) { $0.drop() } }
        if fault != .confirmationLost { after(Self.travelTime) { $0.onEvent?(.writeConfirmed) } }
        if fault != .answerLost { sendState(after: fault == .answerSlow ? Self.slowTime : Self.travelTime) }
    }

    func close() {
        onEvent = nil
    }

    func drop() {
        guard isSubscribed else { return }
        let report = onEvent
        close()
        report?(.ended)
    }

    /// One state is under way at a time. When it has arrived, only the newest one follows.
    func sendState(after delay: Duration = travelTime) {
        guard isSubscribed else { return }
        guard !isStateUnderWay else { return isNewerStateWaiting = true }
        isStateUnderWay = true
        let frame = speaker.host.stateFrame(for: Self.phone)
        after(delay) { link in
            link.isStateUnderWay = false
            link.onEvent?(.state(frame.data))
            guard link.isNewerStateWaiting else { return }
            link.isNewerStateWaiting = false
            link.sendState()
        }
    }

    /// After the end of the link nothing happens any more.
    private func after(_ delay: Duration, _ work: @escaping @MainActor (SimulatedLink) -> Void) {
        _ = speaker.clock.after(delay) { [weak self] in
            guard let self, onEvent != nil else { return }
            work(self)
        }
    }
}
