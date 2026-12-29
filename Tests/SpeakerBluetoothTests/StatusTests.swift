import CoreBluetooth
import SpeakerClient
import Testing
@testable import SpeakerBluetooth

@Suite struct ServiceIdTests {
    /// Typed in a second time. A phone and a speaker with different ids never find each other.
    @Test func theServiceIdsAreFixed() {
        #expect(CBUUID.speakerService.uuidString == "C3FFA9E4-61D7-40B1-95FD-F346BB1957A9")
        #expect(CBUUID.command.uuidString == "E0B4251E-ECDB-44EE-8CE8-3C5F4639BA4C")
        #expect(CBUUID.state.uuidString == "C0629139-F75B-4DCE-AF3A-12B2C60815B0")
    }
}

/// The number of a state or an authorization that no system has today.
private let unheardOf = 99

@Suite struct BluetoothStatusTests {
    /// The text of each problem belongs to the screens. Here each state leads to the right problem,
    /// to ready, or to silence. Only a missing permission asks for the authorization.
    @Test(arguments: [
        (.poweredOn, .ready),
        (.poweredOff, .blocked(.off)),
        (.unsupported, .blocked(.notSupported)),
        (.unknown, .unclear),
        (.resetting, .unclear),
        (CBManagerState(rawValue: unheardOf), .unclear),
    ] as [(CBManagerState?, BluetoothStatus)])
    func everyBluetoothStateHasAMessage(state: CBManagerState?, status: BluetoothStatus) throws {
        let state = try #require(state)
        for authorization in try authorizations() {
            #expect(BluetoothStatus(state, authorization) == status, "authorization \(authorization.rawValue)")
        }
    }

    @Test func aMissingPermissionIsReportedOnlyAfterTheAnswerOfThePerson() throws {
        for authorization in try authorizations() {
            let expected: BluetoothStatus = authorization == .notDetermined ? .unclear : .blocked(.notAllowed)
            #expect(BluetoothStatus(.unauthorized, authorization) == expected, "\(authorization.rawValue)")
        }
    }

    /// The header of CBCentralManager: below "powered off", every peripheral becomes invalid.
    @Test func peripheralsAreKeptOnlyWhileBluetoothIsOnOrOff() {
        #expect(BluetoothStatus.ready.keepsPeripherals)
        #expect(BluetoothStatus.blocked(.off).keepsPeripherals)
        #expect(!BluetoothStatus.blocked(.notAllowed).keepsPeripherals)
        #expect(!BluetoothStatus.blocked(.notSupported).keepsPeripherals)
        #expect(!BluetoothStatus.unclear.keepsPeripherals)
    }

    private func authorizations() throws -> [CBManagerAuthorization] {
        let unknown = try #require(CBManagerAuthorization(rawValue: unheardOf))
        return [.notDetermined, .restricted, .denied, .allowedAlways, unknown]
    }
}
