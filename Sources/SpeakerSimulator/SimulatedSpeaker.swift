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
    public let nearby = NearbySpeaker(id: UUID(), name: "")
    /// Each fault hits one write, in this order.
    public var faults: [SpeakerFault] = []
    public var isInReach = true

    private var host = SpeakerHost<UUID>()

    public init(clock: any Clock<Duration> = ContinuousClock()) {}

    public var state: SpeakerState { host.state }

    /// A change on the speaker itself, by its own controls or its battery.
    public func change(_ change: (inout SpeakerHost<UUID>) -> Void) {}

    public func dropLink() {}
}

@MainActor final class SimulatedLink: SpeakerLink {
    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {}
    func write(_ command: Data) {}
    func close() {}
}
