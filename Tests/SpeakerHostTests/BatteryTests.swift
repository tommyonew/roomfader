import Foundation
import SpeakerHost
import SpeakerProtocol
import Testing

private func playingHost() -> SpeakerHost<Int> {
    var host = SpeakerHost<Int>()
    host.apply(.setPlaying(true))
    return host
}

@Suite struct BatteryTests {
    @Test func losesOnePercentForEveryTwoMinutesOfSound() {
        var host = playingHost()
        host.drainBattery(afterPlayingFor: .seconds(119))
        #expect(host.state.battery.percent == 100)
        host.drainBattery(afterPlayingFor: .seconds(1))
        #expect(host.state.battery.percent == 99)
        host.drainBattery(afterPlayingFor: .seconds(240))
        #expect(host.state.battery.percent == 97)
        #expect(host.state.isPlaying)
    }

    /// Each pair is a length and how often it was played.
    @Test(arguments: [
        ([(.seconds(100), 3)], 98),
        ([(.seconds(100), 3), (.seconds(59), 1)], 98),
        ([(.seconds(100), 3), (.seconds(60), 1)], 97),
        ([(.milliseconds(100), 1199)], 100),
        ([(.milliseconds(100), 1200)], 99),
        ([(.seconds(230), 1), (.seconds(130), 1)], 97),
    ] as [([(Duration, Int)], Int)])
    func shortTimesAddUp(times: [(length: Duration, count: Int)], percent: Int) {
        var host = playingHost()
        for time in times {
            for _ in 0..<time.count {
                host.drainBattery(afterPlayingFor: time.length)
            }
        }
        #expect(host.state.battery.percent == percent)
    }

    @Test func aPauseCostsNothingAndKeepsWhatWasPlayed() {
        var host = SpeakerHost<Int>()
        host.drainBattery(afterPlayingFor: .seconds(1200))
        #expect(host.state.battery.percent == 100)

        host.apply(.setPlaying(true))
        host.drainBattery(afterPlayingFor: .seconds(60))
        host.apply(.setPlaying(false))
        host.drainBattery(afterPlayingFor: .seconds(1200))
        host.apply(.setPlaying(true))
        host.drainBattery(afterPlayingFor: .seconds(59))
        #expect(host.state.battery.percent == 100)
        host.drainBattery(afterPlayingFor: .seconds(1))
        #expect(host.state.battery.percent == 99)
    }

    /// 100 percent of two minutes each are 12,000 seconds.
    @Test func pausesAtZeroAndDoesNotStartAgain() throws {
        var host = playingHost()
        host.drainBattery(afterPlayingFor: .seconds(11_999))
        #expect(host.state.battery.percent == 1)
        #expect(host.state.isPlaying)
        host.drainBattery(afterPlayingFor: .seconds(1))
        #expect(host.state.battery.percent == 0)
        #expect(!host.state.isPlaying)

        try host.receive(Data([1, 9, 4, 1]), from: 1)
        #expect(host.stateFrame(for: 1).data == Data([1, 9, 0, 30, 0, 0, 0, 0, 0, 0]))
        host.apply(.setPlaying(true))
        #expect(!host.state.isPlaying)

        try host.receive(Data([1, 10, 1, 70]), from: 1)
        #expect(host.stateFrame(for: 1).data == Data([1, 10, 0, 70, 0, 0, 0, 0, 0, 0]))
    }

    @Test func anEmptyBatteryIsChargedAndWaitsForACommandToPlay() throws {
        var host = playingHost()
        host.drainBattery(afterPlayingFor: .seconds(50_000))
        #expect(host.state.battery.percent == 0)

        host.chargeBattery()
        #expect(host.state.battery.percent == 100)
        #expect(!host.state.isPlaying)

        try host.receive(Data([1, 9, 4, 1]), from: 1)
        #expect(host.state.isPlaying)
        host.drainBattery(afterPlayingFor: .seconds(119))
        #expect(host.state.battery.percent == 100)
        host.drainBattery(afterPlayingFor: .seconds(1))
        #expect(host.state.battery.percent == 99)
    }

    @Test func chargingWhilePlayingGivesTheFirstPercentItsFullTwoMinutes() {
        var host = playingHost()
        host.drainBattery(afterPlayingFor: .seconds(230))
        host.chargeBattery()
        #expect(host.state.battery.percent == 100)
        #expect(host.state.isPlaying)

        host.drainBattery(afterPlayingFor: .seconds(119))
        #expect(host.state.battery.percent == 100)
        host.drainBattery(afterPlayingFor: .seconds(1))
        #expect(host.state.battery.percent == 99)
    }
}
