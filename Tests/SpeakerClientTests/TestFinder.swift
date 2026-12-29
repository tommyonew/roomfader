import Foundation
import SpeakerClient
import SpeakerProtocol

/// A finder that does only what a test tells it to do.
@MainActor final class TestFinder: SpeakerFinder {
    var onEvent: (@MainActor (FinderEvent) -> Void)?
    private(set) var isSearching = false
    /// Every link that the session has asked for, the newest at the end.
    private(set) var links: [TestLink] = []
    var linksEndAtOnce = false

    /// Without any link this is one that nobody uses, so that the test fails on its own expectation.
    var newestLink: TestLink { links.last ?? TestLink(speaker: kitchen) }

    func startSearch() { isSearching = true }
    func stopSearch() { isSearching = false }

    func link(to speaker: NearbySpeaker) -> any SpeakerLink {
        let link = TestLink(speaker: speaker)
        if linksEndAtOnce { link.whenOpened = .ended }
        links.append(link)
        return link
    }
}

/// Goes on sending when it is closed, because events of an old link can arrive late.
@MainActor final class TestLink: SpeakerLink {
    let speaker: NearbySpeaker
    private(set) var timesOpened = 0
    private(set) var isClosed = false
    private(set) var written: [Data] = []
    /// What the link reports before the call has returned. A radio can do that when it is already gone.
    var whenOpened: LinkEvent?
    var whenWritten: LinkEvent?
    var whenClosed: LinkEvent?
    private var onEvent: (@MainActor (LinkEvent) -> Void)?

    init(speaker: NearbySpeaker) {
        self.speaker = speaker
    }

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) {
        timesOpened += 1
        self.onEvent = onEvent
        if let whenOpened { report(whenOpened) }
    }

    func write(_ command: Data) {
        written.append(command)
        if let whenWritten { report(whenWritten) }
    }

    /// Reports only once, also when it is closed again.
    func close() {
        guard !isClosed else { return }
        isClosed = true
        if let whenClosed { report(whenClosed) }
    }

    func report(_ event: LinkEvent) { onEvent?(event) }
    func report(state bytes: UInt8...) { report(.state(Data(bytes))) }
}

let kitchen = NearbySpeaker(id: UUID(), name: "Kitchen")
let bath = NearbySpeaker(id: UUID(), name: "Bath")

func speakerState(volume: Int, bass: Double = 0, isPlaying: Bool = false, battery: Int = 100) -> SpeakerState {
    SpeakerState(
        volume: Volume(percent: volume), equalizer: Equalizer(bass: bass), isPlaying: isPlaying,
        battery: Battery(percent: battery)
    )
}
