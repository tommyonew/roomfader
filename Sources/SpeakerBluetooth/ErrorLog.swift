import OSLog

private let logger = Logger(subsystem: "Roomfader", category: "Bluetooth")

/// For the check on the iPhone: it shows why a connection ended. Only the domain and the code are written,
/// because the text of an error can hold the name of a device.
func logError(_ error: (any Error)?, in callback: StaticString) {
    guard let error = error as NSError? else { return }
    logger.error("\(callback, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
}
