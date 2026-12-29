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
}
