import CoreBluetooth

/// Made once with uuidgen. iOS remembers the services of a device that it knows, so a new layout needs new ids.
extension CBUUID {
    static var speakerService: CBUUID { CBUUID(string: "C3FFA9E4-61D7-40B1-95FD-F346BB1957A9") }
    static var command: CBUUID { CBUUID(string: "E0B4251E-ECDB-44EE-8CE8-3C5F4639BA4C") }
    static var state: CBUUID { CBUUID(string: "C0629139-F75B-4DCE-AF3A-12B2C60815B0") }
}
