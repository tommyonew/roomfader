/// Tells the commands of one connection apart. It runs from 1 to 255 and then starts at 1 again.
/// There is no number 0, because 0 means "nothing yet" in a state.
public struct CommandNumber: Hashable, Sendable {
    public static let first = CommandNumber(unchecked: 1)

    public let value: UInt8

    public init?(_ value: UInt8) {
        guard value != 0 else { return nil }
        self.value = value
    }

    private init(unchecked value: UInt8) {
        self.value = value
    }

    public var next: CommandNumber {
        value == .max ? .first : CommandNumber(unchecked: value + 1)
    }
}
