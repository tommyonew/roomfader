import Foundation
import SpeakerProtocol

private let attemptLimit = Duration.seconds(8)

/// One link, from the attempt to its end. Each try gets a new one, and after its end it reports nothing more.
/// So an event of an old link that arrives late never touches the new one.
@MainActor final class Connection {
    enum Report {
        case shows(SpeakerState)
        case ended(ConnectionFailure)
    }

    private let link: any SpeakerLink
    private let clock: any Clock<Duration>
    private let onReport: (Report) -> Void
    private var attemptTimer: Task<Void, Never>?
    private var isOver = false

    init(link: any SpeakerLink, clock: any Clock<Duration>, onReport: @escaping (Report) -> Void) {
        self.link = link
        self.clock = clock
        self.onReport = onReport
    }

    func open() {
        attemptTimer = clock.after(attemptLimit) { [weak self] in self?.end(.noAnswer) }
        link.open { [weak self] in self?.receive($0) }
    }

    func close() {
        isOver = true
        attemptTimer?.cancel()
        link.close()
    }

    private func end(_ failure: ConnectionFailure) {
        close()
        onReport(.ended(failure))
    }

    private func receive(_ event: LinkEvent) {
        guard !isOver else { return }
        switch event {
        case .state(let data): receiveState(data)
        case .writeConfirmed, .writeRefused: break
        case .ended: end(.linkEnded)
        }
    }

    private func receiveState(_ data: Data) {
        guard let frame = try? StateFrame(data: data) else { return end(.notUnderstood) }
        attemptTimer?.cancel()
        onReport(.shows(frame.state))
    }
}
