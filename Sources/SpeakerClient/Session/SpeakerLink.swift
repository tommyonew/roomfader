import Foundation

public struct NearbySpeaker: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

public enum BluetoothProblem: Hashable, Sendable {
    case off, notAllowed, notSupported
}

public enum FinderEvent: Equatable, Sendable {
    /// All speakers that this search has found so far, in the order of the list.
    case found([NearbySpeaker])
    /// Bluetooth can't be used. The session closes its link and stops the search by itself.
    case blocked(BluetoothProblem)
    /// Bluetooth can be used, for the first time or again.
    case ready
}

/// Finds speakers and makes the links to them. This protocol and `SpeakerLink` hide the radio.
@MainActor public protocol SpeakerFinder: AnyObject {
    /// Set once by the session. A change of Bluetooth is reported at any time, also when nobody searches.
    /// While the system doesn't know yet whether Bluetooth can be used, nothing is reported.
    var onEvent: (@MainActor (FinderEvent) -> Void)? { get set }

    /// If Bluetooth is not ready yet, the search begins when it is.
    func startSearch()

    /// May be called when no search is under way.
    func stopSearch()

    /// Each try gets a new link, also when it goes to the same speaker.
    func link(to speaker: NearbySpeaker) -> any SpeakerLink
}

public enum LinkEvent: Equatable, Sendable {
    /// The bytes as they came. The session decodes them.
    case state(Data)
    case writeConfirmed
    case writeRefused
    case ended
}

/// One connection to one speaker. It is opened once and never used again after its end.
@MainActor public protocol SpeakerLink: AnyObject {
    /// Connects, finds the service, subscribes to the state and then reads it once. The order matters:
    /// the speaker forgets the old number of a phone that subscribes, so an earlier state could still name it.
    /// It has no time limit of its own. The session closes a link that takes too long.
    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void)

    /// Is followed by exactly one `writeConfirmed` or `writeRefused`, unless the link ends before.
    func write(_ command: Data)

    /// May be called at any time, also while the link opens and after its end.
    func close()
}
