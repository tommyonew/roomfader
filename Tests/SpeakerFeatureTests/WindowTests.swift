import Foundation
import SpeakerAudio
import SpeakerClient
import SpeakerProtocol
import Testing
@testable import SpeakerBluetooth
@testable import SpeakerFeature

@MainActor @Suite struct WindowTests {
    @Test func saysHowManyPhonesAreConnected() {
        let bench = Bench()
        bench.speaker.begin()
        bench.radio.report(.status(.ready))
        bench.radio.report(.serviceAdded(nil))
        #expect(bench.speaker.phones == "No phone connected")
        bench.radio.report(.subscribed(red))
        #expect(bench.speaker.phones == "1 phone connected")
        bench.radio.report(.subscribed(blue))
        #expect(bench.speaker.phones == "2 phones connected")
    }

    @Test func onlyASpeakerThatIsNotFullCanBeCharged() {
        let bench = Bench()
        bench.open()
        #expect(!bench.speaker.canBeCharged)
        bench.speaker.apply(.setPlaying(true))
        bench.clock.jump(by: .seconds(120))
        bench.speaker.apply(.setPlaying(false))
        #expect(bench.speaker.canBeCharged)
        bench.speaker.charge()
        #expect(!bench.speaker.canBeCharged)
    }

    @Test(arguments: [
        (
            .sound(.cannotStart(code: -10875)), "No sound", "Check its sound output, then try again.",
            "Try again", "Code -10875"
        ), (
            .sound(.cannotRender(code: -50)), "No sound", "The music stays paused until you start it.",
            "Try again", "Code -50"
        ), (
            .advertising(code: 9), "Phones can’t find the speaker", "The system didn’t make it visible.",
            "Try again", "Code 9"
        ), (
            .bluetooth(.off), "Bluetooth is off", "The speaker then goes on by itself.", nil, nil
        ), (
            .bluetooth(.notAllowed), "Bluetooth is not allowed",
            "Allow Bluetooth for Roomfader Speaker in System Settings, under Privacy & Security.", "Open Settings", nil
        ), (
            .bluetooth(.notSupported), "Bluetooth is missing",
            "This Mac doesn’t have the Bluetooth that the speaker needs.", nil, nil
        ),
    ] as [(SpeakerProblem, String, String, String?, String?)])
    func eachProblemSaysWhatToDo(problem: SpeakerProblem, title: String, part: String, button: String?, code: String?) {
        let advice = Advice(problem)
        #expect(advice.title == title)
        #expect(advice.text.contains(part))
        #expect(advice.action?.rawValue == button)
        #expect(advice.code == code)
    }

    /// Ten bytes, and ’ takes three of them.
    @Test(arguments: [
        ("Kitchen", "Kitchen"), ("Living room", "Living roo"), ("Maria’s MacBook Air", "Maria’s"),
        ("Café Zoé 2", "Café Zoé"), ("Bath 🛁🛁", "Bath 🛁"), ("", "Speaker"), ("  ", "Speaker"),
    ])
    func theNameFitsIntoTheAdvertising(name: String, short: String) {
        let bench = Bench(name: name)
        bench.open()
        #expect(bench.speaker.name == short)
        #expect(bench.radio.newCalls().last == "advertise \(short)")
    }

    /// Between two values that the speaker knows, so each control has to know the right steps.
    @Test func theWindowSendsItsCommandsToTheSpeaker() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        try window.move("Volume", to: 60.4)
        #expect(bench.speaker.state.volume == Volume(percent: 60))
        try window.move("Treble", to: -3.3)
        #expect(bench.speaker.state.equalizer == Equalizer(treble: -3.5))
        #expect(bench.radio.newStates(for: red).last == [1, 0, 0, 60, 100, 0, 0, 0, 0, 0xF9])
    }

    /// The phones hear each value on the way, not only the last one.
    @Test func theMouseMovesTheVolume() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        _ = bench.radio.newStates(for: red)
        try window.drag("Volume", to: [40, 55, 60])
        #expect(bench.radio.newStates(for: red).map { $0[3] } == [40, 55, 60])
        // After the drag, a key moves the slider again.
        try window.move("Volume", to: 65)
        #expect(bench.speaker.state.volume == Volume(percent: 65))
    }

    /// The mouse goes on moving at once, before the window has shown the change of the phone.
    @Test func aPhoneTakesTheVolumeAwayFromTheMouse() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        _ = bench.radio.newStates(for: red)
        try window.drag("Volume", to: [80, 85]) { bench.radio.write([1, 1, 1, 10]) }
        #expect(bench.radio.newStates(for: red).map { $0[3] } == [80, 10])
        #expect(bench.speaker.state.volume == Volume(percent: 10))
    }

    @Test func theButtonsPlayChargeAndChooseAPreset() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        #expect(window.selected == ["Flat"])
        try window.press("Punch")
        #expect(bench.speaker.state.equalizer == Equalizer(bass: 6, lowMid: 1, mid: -1.5, highMid: 2, treble: 4))
        #expect(window.selected == ["Punch"])
        try window.press("Play")
        #expect(bench.speaker.state.isPlaying)
        bench.clock.jump(by: .seconds(120))
        try window.press("Pause")
        #expect(!bench.speaker.state.isPlaying)
        #expect(bench.speaker.state.battery == Battery(percent: 99))
        try window.press("Charge")
        #expect(bench.speaker.state.battery == Battery(percent: 100))
    }

    /// By itself, AppKit shows VoiceOver the cell of a slider, without a name and with steps of its own.
    @Test func voiceOverFindsEachSliderWithItsNameItsValueAndItsSteps() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        let bands = ["Bass", "Low mid", "Mid", "High mid", "Treble"].map { "\($0), 0 decibels" }
        #expect(window.sliders == ["Volume, 30 percent"] + bands)
        try window.step("Volume", isUp: true)
        #expect(bench.speaker.state.volume == Volume(percent: 35))
        try window.step("Bass", isUp: false)
        #expect(bench.speaker.state.equalizer == Equalizer(bass: -1))
        #expect(window.sliders.prefix(2) == ["Volume, 35 percent", "Bass, minus 1 decibel"])
    }

    /// The step comes at once, before the window has shown the change of the phone.
    @Test func voiceOverStepsFromTheValueOfThePhone() throws {
        let bench = Bench()
        bench.open()
        let window = DrawnWindow(bench.speaker)
        bench.radio.write([1, 1, 1, 10])
        try window.step("Volume", isUp: true)
        #expect(bench.speaker.state.volume == Volume(percent: 15))
    }

    @Test func aProblemIsShownUntilTryAgainRepairsIt() throws {
        let bench = Bench(isOutputThere: false)
        bench.open()
        let window = DrawnWindow(bench.speaker)
        #expect(window.names.contains("No sound"))
        #expect(window.names.contains("Code -10875"))
        bench.isOutputThere = true
        try window.press("Try again")
        #expect(bench.speaker.problems.isEmpty)
        #expect(!window.names.contains("No sound"))
    }
}
