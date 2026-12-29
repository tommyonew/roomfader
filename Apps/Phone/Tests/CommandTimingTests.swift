import Foundation
import SpeakerProtocol
import Testing

@MainActor @Suite struct CommandTimingTests {
    @MainActor private final class Bench {
        var time = Duration.zero
        var sent: [SpeakerCommand] = []
        var reports: [String] = []

        func timing(count: Int) -> CommandTiming {
            let timing = CommandTiming(count: count) { self.time }
            timing.send = { self.sent.append($0) }
            timing.report = { self.reports.append($0) }
            return timing
        }
    }

    private let bench = Bench()
    /// Sequence 1, volume 20. Sequence 2, volume 21.
    private let first = Data([1, 1, 1, 20]), second = Data([1, 2, 1, 21])

    private func state(naming number: UInt8) -> Data { Data([1, number, 0, 20, 100, 0, 0, 0, 0, 0]) }

    @Test func aCommandIsTimedUntilTheStateThatNamesIt() {
        let timing = bench.timing(count: 2)
        timing.linkOpened()
        #expect(bench.sent == [])
        timing.heard(state(naming: 0))
        #expect(bench.sent == [.setVolume(Volume(percent: 20))])
        bench.time = .milliseconds(10)
        timing.wrote(first)
        // Somebody else changed something, so this is no answer.
        bench.time = .milliseconds(20)
        timing.heard(state(naming: 0))
        #expect(bench.sent.count == 1)
        bench.time = .milliseconds(40)
        // The time of the app itself doesn't count, and the session has to know the answer before the next command.
        timing.heard(state(naming: 1)) {
            bench.time = .milliseconds(45)
            #expect(bench.sent.count == 1)
        }
        #expect(bench.sent == [.setVolume(Volume(percent: 20)), .setVolume(Volume(percent: 21))])
        bench.time = .milliseconds(50)
        timing.wrote(second)
        bench.time = .milliseconds(150)
        timing.heard(state(naming: 2))
        #expect(bench.reports == [CommandTiming.summary(of: [.milliseconds(30), .milliseconds(100)])])
        timing.heard(state(naming: 2))
        #expect(bench.sent.count == 2)
        #expect(bench.reports.count == 1)
    }

    /// The command was lost with the link. Its time is not known, so it doesn't count.
    @Test func afterADropTheCommandIsSentAgain() {
        let timing = bench.timing(count: 1)
        timing.linkOpened()
        timing.heard(state(naming: 0))
        timing.wrote(first)
        bench.time = .seconds(3)
        timing.linkOpened()
        timing.heard(state(naming: 0))
        #expect(bench.sent.count == 2)
        timing.wrote(first)
        bench.time = .milliseconds(3_025)
        timing.heard(state(naming: 1))
        #expect(bench.reports == [CommandTiming.summary(of: [.milliseconds(25)])])
    }

    /// 1 to 200 milliseconds, in another order. The slowest 5 percent are 191 to 200.
    @Test func theSummaryHasTheMedianAndTheSlowestFivePercent() {
        let times = (0..<200).map { Duration.milliseconds($0 * 77 % 200 + 1) }
        let lines = CommandTiming.summary(of: times).split(separator: "\n")
        #expect(lines.first == "200 commands: median 100.5 ms, slowest 5 percent from 191.0 ms, slowest 200.0 ms")
        #expect(lines.last?.hasPrefix("In order, in ms: 1.0 78.0 155.0 32.0 ") == true)
    }
}
