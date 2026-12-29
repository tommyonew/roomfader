import Foundation
import SpeakerClient
import SpeakerProtocol
import Testing
@testable import RemoteFeature

let kitchen = NearbySpeaker(id: UUID(), name: "Kitchen")

/// The message of a state, or nil when the state shows something else.
private func message(_ state: SessionState) -> Message? {
    guard case .message(let message) = Screen(state) else { return nil }
    return message
}

private func buttons(_ message: Message?) -> [String]? { message?.actions.map(\.rawValue) }

@Suite struct ScreenTests {
    @Test func offersToFindSpeakers() {
        let idle = message(.idle)
        #expect(idle?.title == "Roomfader")
        #expect(buttons(idle) == ["Find speakers"])
        #expect(idle?.isBusy == false)
    }

    @Test func showsTheSpeakersFoundSoFar() {
        #expect(Screen(.searching(found: [], failure: nil)) == .list([], problem: nil))
        #expect(Screen(.searching(found: [kitchen], failure: nil)) == .list([kitchen], problem: nil))
    }

    @Test(arguments: [
        (.noAnswer, "The speaker didn’t answer. Move closer and choose it again."),
        (.linkEnded, "The connection ended too early. Choose the speaker again."),
        (.notUnderstood, "This app and the speaker don’t understand each other. One of them may need an update."),
    ] as [(ConnectionFailure, String)])
    func theListSaysWhyTheConnectionFailed(failure: ConnectionFailure, reason: String) {
        #expect(Screen(.searching(found: [kitchen], failure: failure)) == .list([kitchen], problem: reason))
    }

    @Test func namesTheSpeakerWhileConnecting() {
        let connecting = message(.connecting(to: kitchen))
        #expect(connecting?.title == "Connecting to Kitchen")
        #expect(connecting?.text == "This takes a few seconds.")
        #expect(connecting?.isBusy == true)
        #expect(buttons(connecting) == ["Cancel"])
    }

    @Test func aLostSpeakerCanBeTriedAgainOrLeft() {
        let lost = message(.lost(kitchen))
        #expect(lost?.title == "Can’t reach Kitchen")
        #expect(lost?.text == "It may be switched off or too far away.")
        #expect(lost?.isBusy == false)
        #expect(buttons(lost) == ["Try again", "Choose another speaker"])
    }

    @Test(arguments: [
        (.off, "Bluetooth is off", "Turn it on in Control Center or in Settings. Roomfader then goes on by itself.", ["Back"]),
        (.notAllowed, "Bluetooth is not allowed", "Roomfader needs it to reach a speaker. Allow Bluetooth for Roomfader in Settings.", ["Open Settings", "Back"]),
        (.notSupported, "Bluetooth is missing", "This device doesn’t have the Bluetooth that Roomfader needs. Use another iPhone.", ["Back"]),
    ] as [(BluetoothProblem, String, String, [String])])
    func saysWhyBluetoothIsBlocked(problem: BluetoothProblem, title: String, text: String, labels: [String]) {
        let blocked = message(.blocked(problem))
        #expect(blocked?.title == title)
        #expect(blocked?.text == text)
        #expect(blocked?.isBusy == false)
        #expect(buttons(blocked) == labels)
    }

    @Test func onlyTheWayForwardStandsOut() {
        #expect(message(.idle)?.actions.filter(\.isMain) == [.findSpeakers])
        #expect(message(.connecting(to: kitchen))?.actions.filter(\.isMain) == [])
        #expect(message(.lost(kitchen))?.actions.filter(\.isMain) == [.tryAgain])
        #expect(message(.blocked(.off))?.actions.filter(\.isMain) == [])
        #expect(message(.blocked(.notAllowed))?.actions.filter(\.isMain) == [.openSettings])
    }

    /// A screen with a new name starts at its top. One that only changes its values stays where it is.
    @Test func onlyADifferentScreenGetsADifferentName() {
        let state = SpeakerState(
            volume: Volume(percent: 45), equalizer: .flat, isPlaying: false, battery: Battery(percent: 88)
        )
        let connected = Screen(.connected(to: kitchen, showing: state)).id
        #expect(connected == Screen(.reconnecting(to: kitchen, last: state, attempt: 3)).id)
        let list = Screen(.searching(found: [], failure: nil)).id
        #expect(list == Screen(.searching(found: [kitchen], failure: .noAnswer)).id)
        let messages: [SessionState] = [
            .idle, .connecting(to: kitchen), .lost(kitchen), .blocked(.off), .blocked(.notAllowed),
        ]
        #expect(Set(messages.map { Screen($0).id } + [connected, list]).count == 7)
    }
}
