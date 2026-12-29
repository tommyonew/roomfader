import SpeakerClient
import Testing
@testable import SpeakerBluetooth

@MainActor @Suite struct FinderTests {
    private let radio = FakeCentral()
    private let finder: BluetoothFinder
    private let log = Log<FinderEvent>()

    init() {
        finder = BluetoothFinder(radio: radio)
        finder.onEvent = log.add
    }

    private func hear(_ speaker: NearbySpeaker, advertised: String?, cached: String? = nil) {
        radio.report(.heard(speaker.id, advertisedName: advertised, cachedName: cached))
    }

    /// The question for permission comes with the first search, and not when the app starts.
    @Test func theSearchBeginsWhenBluetoothIsReady() {
        #expect(radio.newCalls() == [])
        finder.startSearch()
        #expect(radio.newCalls() == [.turnOn])
        #expect(log.new() == [])
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.scan])
        #expect(log.new() == [.ready])
    }

    @Test func aSearchStartsAndStopsOnce() {
        radio.report(.status(.ready))
        finder.stopSearch()
        #expect(radio.newCalls() == [])
        finder.startSearch()
        #expect(radio.newCalls() == [.turnOn, .scan])
        finder.stopSearch()
        #expect(radio.newCalls() == [.stopScan])
        finder.stopSearch()
        #expect(radio.newCalls() == [])
    }

    /// The fake radio fails the test when it is called too early.
    @Test(arguments: [BluetoothStatus.blocked(.off), .blocked(.notAllowed), .blocked(.notSupported), .unclear])
    func withoutBluetoothTheRadioIsLeftAlone(status: BluetoothStatus) {
        finder.startSearch()
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.turnOn, .scan])
        radio.report(.status(status))
        finder.stopSearch()
        finder.startSearch()
        finder.stopSearch()
        #expect(radio.newCalls() == [.turnOn])
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [])
    }

    @Test func reportsEveryChangeOfBluetoothAlsoWhenNobodySearches() {
        radio.report(.status(.unclear))
        #expect(log.new() == [])
        radio.report(.status(.ready))
        radio.report(.status(.blocked(.off)))
        radio.report(.status(.unclear))
        radio.report(.status(.blocked(.notAllowed)))
        radio.report(.status(.ready))
        #expect(log.new() == [.ready, .blocked(.off), .blocked(.notAllowed), .ready])
    }

    /// The person was not told that the search had stopped, so it has to go on by itself.
    @Test func theSearchGoesOnAfterAReset() {
        finder.startSearch()
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.turnOn, .scan])
        radio.report(.status(.unclear))
        radio.report(.status(.ready))
        #expect(radio.newCalls() == [.scan])
    }

    @Test func listsAllSpeakersInTheOrderInWhichTheyWereFound() {
        radio.report(.status(.ready))
        finder.startSearch()
        _ = log.new()
        hear(kitchen, advertised: "Kitchen")
        hear(bath, advertised: "Bath")
        #expect(log.new() == [.found([kitchen]), .found([kitchen, bath])])
        hear(kitchen, advertised: "Kitchen")
        #expect(log.new() == [])
    }

    /// iOS keeps the name of a device that it has met before, and the person may have changed it since.
    @Test func theAdvertisedNameWinsOverTheCachedOne() {
        radio.report(.status(.ready))
        finder.startSearch()
        _ = log.new()
        let steps: [(advertised: String?, cached: String?, shown: String)] = [
            (nil, nil, "Speaker"),
            (nil, "Old name", "Old name"),
            ("Kitchen", "Old name", "Kitchen"),
            ("Dining room", "Old name", "Dining room"),
        ]
        for step in steps {
            hear(kitchen, advertised: step.advertised, cached: step.cached)
            #expect(log.new() == [.found([NearbySpeaker(id: kitchen.id, name: step.shown)])])
        }
    }

    @Test func aLaterPacketWithoutANameKeepsTheAdvertisedOne() {
        radio.report(.status(.ready))
        finder.startSearch()
        hear(kitchen, advertised: "Kitchen")
        _ = log.new()
        hear(kitchen, advertised: nil, cached: "Old name")
        hear(kitchen, advertised: nil)
        #expect(log.new() == [])
    }

    @Test func aNewSearchStartsWithAnEmptyList() {
        radio.report(.status(.ready))
        finder.startSearch()
        hear(kitchen, advertised: "Kitchen")
        finder.stopSearch()
        _ = log.new()
        hear(bath, advertised: "Bath")
        #expect(log.new() == [])
        finder.startSearch()
        hear(bath, advertised: "Bath")
        #expect(log.new() == [.found([bath])])
    }
}
