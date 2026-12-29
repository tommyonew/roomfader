import CoreBluetooth

extension CBUUID {
    static var speakerService: CBUUID { CBUUID(string: "0000") }
    static var command: CBUUID { CBUUID(string: "0000") }
    static var state: CBUUID { CBUUID(string: "0000") }
}
