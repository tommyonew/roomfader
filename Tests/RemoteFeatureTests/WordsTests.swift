import SpeakerProtocol
import Testing
@testable import RemoteFeature

@Suite struct WordsTests {
    @Test(arguments: [(0, "0%", "0 percent"), (60, "60%", "60 percent"), (100, "100%", "100 percent")])
    func aVolumeIsShownAndSpoken(percent: Int, text: String, spoken: String) {
        #expect(Volume(percent: percent).text == text)
        #expect(Volume(percent: percent).spoken == spoken)
    }

    @Test(arguments: [(0, 0), (59.4, 59), (59.5, 60), (99.6, 100)])
    func aSliderBetweenTwoValuesTakesTheNearest(position: Double, percent: Int) {
        #expect(Volume(position: position) == Volume(percent: percent))
    }

    @Test(arguments: [
        (0, "0 dB", "0 decibels"),
        (3, "+3 dB", "plus 3 decibels"),
        (3.5, "+3.5 dB", "plus 3.5 decibels"),
        (1, "+1 dB", "plus 1 decibel"),
        (0.5, "+0.5 dB", "plus 0.5 decibels"),
        (-1, "−1 dB", "minus 1 decibel"),
        (-0.5, "−0.5 dB", "minus 0.5 decibels"),
        (-12, "−12 dB", "minus 12 decibels"),
    ])
    func aGainIsShownAndSpokenWithItsSign(decibels: Double, text: String, spoken: String) {
        #expect(Gain(decibels: decibels).text == text)
        #expect(Gain(decibels: decibels).spoken == spoken)
    }

    @Test func bandsAndPresetsHaveNames() {
        #expect(Band.allCases.map(\.name) == ["Bass", "Low mid", "Mid", "High mid", "Treble"])
        #expect(Preset.allCases.map(\.name) == ["Flat", "Warm", "Vocal", "Punch", "Night"])
    }

    @Test(arguments: [
        (100, "battery.100percent"), (88, "battery.100percent"), (87, "battery.75percent"),
        (63, "battery.75percent"), (62, "battery.50percent"), (38, "battery.50percent"),
        (37, "battery.25percent"), (13, "battery.25percent"), (12, "battery.0percent"), (0, "battery.0percent"),
    ])
    func theBatteryPictureIsTheNearest(percent: Int, symbol: String) {
        #expect(Battery(percent: percent).symbol == symbol)
    }

    @Test func theBatteryIsShownAndSpoken() {
        #expect(Battery(percent: 88).text == "88%")
        #expect(Battery(percent: 88).spoken == "88 percent")
    }
}
