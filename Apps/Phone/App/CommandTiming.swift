import Foundation
import SpeakerClient
import SpeakerProtocol

/// Measures on a real iPhone how long a command takes: from its write to the state that names its number.
/// It sends the next one when the answer is there, so no command waits for another.
@MainActor final class CommandTiming {
    var send: (SpeakerCommand) -> Void = { _ in }
    var report: (String) -> Void = { _ in }

    init(count: Int, now: @escaping () -> Duration) {}

    func linkOpened() {}
    func wrote(_ command: Data) {}
    func heard(_ state: Data, passOn: () -> Void = {}) {}

    static func summary(of times: [Duration]) -> String { "" }
}
