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
        timing.linkOpened(toSimulated: false)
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
        #expect(bench.reports == ["""
            Speaker over Bluetooth: 2 of 2 commands answered
            Median 65.0 ms, slowest 5 percent from 100.0 ms, slowest 100.0 ms
            In order, in ms: 30.0 100.0
            """])
        timing.heard(state(naming: 2))
        #expect(bench.sent.count == 2)
        #expect(bench.reports.count == 1)
    }

    /// After connecting again, the phone sends nothing by itself. A command without an answer must not be hidden.
    @Test func aDropEndsTheMeasurementAndTheReportSaysSo() {
        let timing = bench.timing(count: 3)
        timing.linkOpened(toSimulated: false)
        timing.heard(state(naming: 0))
        timing.wrote(first)
        bench.time = .milliseconds(25)
        timing.heard(state(naming: 1))
        timing.wrote(second)
        timing.linkEnded()
        #expect(bench.reports == ["""
            Speaker over Bluetooth: 1 of 3 commands answered
            Then the link ended, and the last command had no answer
            Median 25.0 ms, slowest 5 percent from 25.0 ms, slowest 25.0 ms
            In order, in ms: 25.0
            """])
        timing.linkOpened(toSimulated: false)
        timing.heard(state(naming: 0))
        // Somebody moves a slider. That must not fill up the measurement.
        for (command, number) in [(first, 1), (second, 2)] as [(Data, UInt8)] {
            timing.wrote(command)
            timing.heard(state(naming: number))
        }
        timing.linkEnded()
        #expect(bench.sent.count == 2)
        #expect(bench.reports.count == 1)
    }

    @Test func anAttemptThatNeverConnectedIsNoMeasurement() {
        let timing = bench.timing(count: 1)
        timing.linkOpened(toSimulated: false)
        timing.linkEnded()
        #expect(bench.reports == [])
        timing.linkOpened(toSimulated: false)
        timing.heard(state(naming: 0))
        #expect(bench.sent.count == 1)
    }

    /// 1 to 200 milliseconds, in another order. The slowest 5 percent are 191 to 200.
    @Test func theSummaryHasTheMedianAndTheSlowestFivePercent() {
        let times = (0..<200).map { Duration.milliseconds($0 * 77 % 200 + 1) }
        let lines = CommandTiming.summary(of: times, asked: 200, isSimulated: false).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines.first == "Speaker over Bluetooth: 200 of 200 commands answered")
        #expect(lines.dropFirst().first == "Median 100.5 ms, slowest 5 percent from 191.0 ms, slowest 200.0 ms")
        #expect(lines.last?.hasPrefix("In order, in ms: 1.0 78.0 155.0 32.0 ") == true)
    }

    /// A tap on the wrong row must not give a file that looks like a result of Bluetooth.
    @Test func theSummarySaysThatTheSpeakerIsSimulated() {
        #expect(CommandTiming.summary(of: [], asked: 5, isSimulated: true) == """
            Simulated speaker, no Bluetooth: 0 of 5 commands answered
            Then the link ended, and the last command had no answer
            """)
    }
}
