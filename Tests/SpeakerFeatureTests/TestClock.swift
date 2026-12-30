import Synchronization

/// A clock that stands still until a test moves it. It is the one of SpeakerClientTests without its extras,
/// because two test targets can't share a file.
final class TestClock: Clock {
    struct Instant: InstantProtocol {
        var time = Duration.zero

        func advanced(by duration: Duration) -> Instant { Instant(time: time + duration) }
        func duration(to other: Instant) -> Duration { other.time - time }
        static func < (left: Instant, right: Instant) -> Bool { left.time < right.time }
    }

    private struct Sleeper {
        let id: Int
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = Instant()
        var lastID = 0
        var sleepers: [Sleeper] = []

        mutating func remove(_ id: Int) -> Sleeper? {
            sleepers.firstIndex { $0.id == id }.map { sleepers.remove(at: $0) }
        }

        mutating func wakeNext(until end: Instant) -> Sleeper? {
            let next = sleepers.min { ($0.deadline, $0.id) < ($1.deadline, $1.id) }
            guard let next, next.deadline <= end else { return nil }
            now = max(now, next.deadline)
            return remove(next.id)
        }
    }

    private let state = Mutex(State())

    var now: Instant { state.withLock { $0.now } }
    var minimumResolution: Duration { .zero }
    var sleeperCount: Int { state.withLock { $0.sleepers.count } }

    /// Stops at each deadline on the way, so that a timer that starts another one sees the right time.
    @MainActor func advance(by duration: Duration) async {
        await letTasksRun()
        let end = now.advanced(by: duration)
        while let sleeper = state.withLock({ $0.wakeNext(until: end) }) {
            sleeper.continuation.resume()
            await letTasksRun()
        }
        state.withLock { $0.now = end }
    }

    /// Moves the time before any task gets a turn, as on a Mac that is busy.
    func jump(by duration: Duration) {
        state.withLock { $0.now = $0.now.advanced(by: duration) }
    }

    @MainActor func letTasksRun() async {
        for _ in 0..<4 {
            await Self.letOtherThreadsWork()
            await Task.yield()
        }
    }

    @concurrent private nonisolated static func letOtherThreadsWork() async { await Task.yield() }

    @MainActor func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = state.withLock { state in
            state.lastID += 1
            return state.lastID
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                fallAsleep(Sleeper(id: id, deadline: deadline, continuation: continuation))
            }
        } onCancel: {
            state.withLock { $0.remove(id) }?.continuation.resume(throwing: CancellationError())
        }
    }

    private func fallAsleep(_ sleeper: Sleeper) {
        if Task.isCancelled {
            sleeper.continuation.resume(throwing: CancellationError())
        } else {
            state.withLock { $0.sleepers.append(sleeper) }
        }
    }
}
