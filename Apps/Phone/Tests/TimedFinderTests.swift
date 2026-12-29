import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing

@MainActor private final class PlayedLink: SpeakerLink {
    var onEvent: (@MainActor (LinkEvent) -> Void)?
    var writes: [Data] = []
    var whileWriting: () -> Void = {}

    func open(onEvent: @escaping @MainActor (LinkEvent) -> Void) { self.onEvent = onEvent }
    func write(_ command: Data) {
        writes.append(command)
        whileWriting()
    }
    func close() { onEvent = nil }
}

@MainActor private final class PlayedFinder: SpeakerFinder {
    var onEvent: (@MainActor (FinderEvent) -> Void)?
    let link = PlayedLink()

    func startSearch() {}
    func stopSearch() {}
    func link(to speaker: NearbySpeaker) -> any SpeakerLink { link }
}

@MainActor @Suite struct TimedFinderTests {
    private let kitchen = NearbySpeaker(id: UUID(), name: "Kitchen")
    private let simulated = NearbySpeaker(id: UUID(), name: "Simulated speaker")
    private let played = PlayedFinder()
    private let command = Data([1, 1, 1, 20])

    private func state(naming number: UInt8) -> Data { Data([1, number, 0, 20, 100, 0, 0, 0, 0, 0]) }

    @Test func passesEverythingOnOnceAndInOrder() {
        let finder = TimedFinder(played, timing: CommandTiming(count: 1) { .zero }, simulated: simulated.id)
        let link = finder.link(to: kitchen)
        var heard: [LinkEvent] = []
        link.open { heard.append($0) }
        let events: [LinkEvent] = [
            .state(state(naming: 0)), .writeConfirmed, .state(state(naming: 1)), .writeRefused, .ended,
        ]
        for event in events { played.link.onEvent?(event) }
        #expect(heard == events)
        link.write(command)
        #expect(played.link.writes == [command])
        link.close()
        #expect(played.link.onEvent == nil)
    }

    /// The write itself takes 5 milliseconds here, and they belong to the time of the command.
    @Test(arguments: [(false, "Speaker over Bluetooth"), (true, "Simulated speaker, no Bluetooth")])
    func timesTheWholeWriteAndNamesTheKindOfSpeaker(isSimulated: Bool, kind: String) {
        var time = Duration.zero
        var reports: [String] = []
        let timing = CommandTiming(count: 1) { time }
        let finder = TimedFinder(played, timing: timing, simulated: simulated.id)
        let link = finder.link(to: isSimulated ? simulated : kitchen)
        played.link.whileWriting = { time += .milliseconds(5) }
        timing.send = { _ in link.write(command) }
        timing.report = { reports.append($0) }
        link.open { _ in }
        played.link.onEvent?(.state(state(naming: 0)))
        #expect(played.link.writes == [command])
        time = .milliseconds(30)
        played.link.onEvent?(.state(state(naming: 1)))
        #expect(reports.count == 1)
        #expect(reports.first?.hasPrefix("\(kind): 1 of 1 commands answered\nMedian 30.0 ms") == true)
    }

    /// The link breaks, or the session closes it because no answer came.
    @Test(arguments: [false, true])
    func eachEndOfTheLinkEndsTheMeasurement(isClosed: Bool) {
        var reports: [String] = []
        let timing = CommandTiming(count: 2) { .zero }
        let link = TimedFinder(played, timing: timing, simulated: simulated.id).link(to: kitchen)
        timing.report = { reports.append($0) }
        link.open { _ in }
        played.link.onEvent?(.state(state(naming: 0)))
        if isClosed { link.close() } else { played.link.onEvent?(.ended) }
        #expect(reports == [CommandTiming.summary(of: [], asked: 2, isSimulated: false)])
    }
}
