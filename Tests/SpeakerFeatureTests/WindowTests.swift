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
        try window.drag("Volume", to: 60.4)
        #expect(bench.speaker.state.volume == Volume(percent: 60))
        try window.drag("Treble", to: -3.3)
        #expect(bench.speaker.state.equalizer == Equalizer(treble: -3.5))
        #expect(bench.radio.newStates(for: red).last == [1, 0, 0, 60, 100, 0, 0, 0, 0, 0xF9])
    }
}
