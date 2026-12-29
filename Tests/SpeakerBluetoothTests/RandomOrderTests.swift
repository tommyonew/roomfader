import Foundation
import SpeakerClient
import Testing
@testable import SpeakerBluetooth

/// Opens and closes links to one speaker in every order, while the callbacks of the old ones are still on the way.
@MainActor @Suite(.timeLimit(.minutes(1))) struct RandomOrderTests {
    @Test func noCallbackEverReachesTheLinkOfAnotherConnection() {
        var states = 0, silentCancels = 0, lateGoodbyes = 0, failedSteps = 0
        for seed in UInt64(1)...2000 {
            let run = RandomOrder(seed: seed)
            run.play()
            states += run.stateCount
            silentCancels += run.radio.silentCancels
            lateGoodbyes += run.radio.lateGoodbyes
            failedSteps += run.radio.failedSteps
        }
        // Without these, the runs would prove little.
        #expect(states > 1000)
        #expect(silentCancels > 500)
        #expect(lateGoodbyes > 1000)
        #expect(failedSteps > 1000)
    }
}

@MainActor private final class RandomOrder {
    let radio: UnrulyCentral
    private(set) var stateCount = 0
    private let seed: UInt64
    private let finder: BluetoothFinder
    private var random: SeededRandom
    private var link: (any SpeakerLink)?
    private var hasState = false

    init(seed: UInt64) {
        self.seed = seed
        random = SeededRandom(seed: seed)
        radio = UnrulyCentral(random: SeededRandom(seed: seed &+ 1_000_000))
        finder = BluetoothFinder(radio: radio)
    }

    func play() {
        radio.switchTo(.ready)
        for _ in 0..<200 {
            switch random.next(below: 12) {
            case 0...4: radio.deliverNext()
            case 5...7: radio.somethingHappens()
            case 8, 9: link == nil ? open() : closeByThePerson()
            case 10: link?.write(Data([1]))
            default: radio.switchTo([.ready, .ready, .unclear, .blocked(.off)][random.next(below: 4)])
            }
        }
        checkThatTheSpeakerIsStillInReach()
    }

    /// Whatever happened before, one link is enough when nothing goes wrong any more.
    private func checkThatTheSpeakerIsStillInReach() {
        radio.isCalm = true
        close()
        radio.switchTo(.ready)
        open()
        for _ in 0..<20 {
            radio.somethingHappens()
            radio.deliverNext()
        }
        #expect(hasState, "seed \(seed): the speaker is out of reach for ever")
    }

    /// The session waits half a second before a new try, so a connection that was reported before has arrived by then.
    private func open() {
        while radio.isConnectionStillReported { radio.deliverNext() }
        radio.newestLink += 1
        let number = radio.newestLink
        hasState = false
        let new = finder.link(to: kitchen)
        link = new
        new.open { [weak self] in self?.check($0, for: number) }
    }

    /// A link that still waits is closed after eight seconds or by hand. After that the speaker must be found again,
    /// and this callback stands behind all the old ones. So in both cases, nothing old is on the way any more.
    private func closeByThePerson() {
        while !radio.newestLinkHasConnected, radio.hasCallbacks { radio.deliverNext() }
        close()
    }

    private func close() {
        link?.close()
        link = nil
    }

    private func check(_ event: LinkEvent, for number: Int) {
        #expect(number == radio.newestLink && link != nil, "seed \(seed): \(event) after the end")
        let source = radio.underWay
        switch event {
        case .state(let data):
            #expect(data == Data([UInt8(number)]), "seed \(seed): a state of another connection")
            hasState = true
            stateCount += 1
        case .writeConfirmed: #expect(source?.link == number, "seed \(seed): a write of another connection")
        // Without a source, the link has refused it itself, because it wasn't subscribed yet.
        case .writeRefused: #expect(source == nil || source?.link == number, "seed \(seed): refused by another one")
        case .ended:
            #expect(source?.link == number || !radio.isOn, "seed \(seed): ended by another connection")
            link = nil
        }
    }
}
