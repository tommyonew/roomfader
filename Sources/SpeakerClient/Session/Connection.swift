import Foundation
import SpeakerProtocol

private let attemptLimit = Duration.seconds(8)
private let answerLimit = Duration.seconds(2)

/// One link, from the attempt to its end. Each try gets a new one, and after its end it reports nothing more.
/// So an event of an old link that arrives late never touches the new one, and its commands are gone with it.
@MainActor final class Connection {
    enum Report {
        case shows(SpeakerState, received: SpeakerState)
        case ended(ConnectionFailure)
    }

    private let link: any SpeakerLink
    private let clock: any Clock<Duration>
    private let onReport: (Report) -> Void
    private var attemptTimer: Task<Void, Never>?
    /// The numbers in the order of their writes. Each has its own time, counted from its write.
    private var answerTimers: [(number: CommandNumber, timer: Task<Void, Never>)] = []
    /// Both are there from the first state on.
    private var received: SpeakerState?
    private var queue: CommandQueue?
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

    /// Before the first state there is no queue, so the command is gone.
    func send(_ command: SpeakerCommand) {
        queue?.add(command)
        writeNext()
        show()
    }

    func close() {
        isOver = true
        attemptTimer?.cancel()
        answerTimers.forEach { $0.timer.cancel() }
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
        case .writeConfirmed:
            queue?.confirmWrite()
            stopAnsweredTimers()
            writeNext()
        case .writeRefused: end(.notUnderstood)
        case .ended: end(.linkEnded)
        }
    }

    private func receiveState(_ data: Data) {
        guard let frame = try? StateFrame(data: data) else { return end(.notUnderstood) }
        attemptTimer?.cancel()
        received = frame.state
        if queue == nil { queue = CommandQueue(firstState: frame.state) }
        queue?.receive(frame)
        stopAnsweredTimers()
        writeNext()
        show()
    }

    private func writeNext() {
        guard let frame = queue?.takeNext() else { return }
        let timer = clock.after(answerLimit) { [weak self] in self?.end(.noAnswer) }
        answerTimers.append((frame.number, timer))
        link.write(frame.data)
    }

    /// The timers are in the order of the numbers, so all before the oldest command in flight are done.
    private func stopAnsweredTimers() {
        while let first = answerTimers.first, first.number != queue?.oldestInFlight {
            first.timer.cancel()
            answerTimers.removeFirst()
        }
    }

    private func show() {
        guard !isOver, let queue, let received else { return }
        onReport(.shows(queue.shown, received: received))
    }
}
