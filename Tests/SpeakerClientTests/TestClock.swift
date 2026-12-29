import SpeakerClient
import Synchronization
import Testing

/// A clock that stands still until a test moves it.
///
/// The session and the simulated speaker run on the main actor, and it works through its jobs in their order.
/// But a task that falls asleep or wakes up visits another thread on the way, because `Clock.sleep` belongs to
/// no actor. So a turn lets the other threads work too. With turns of the main actor only, about one of 3000
/// random runs went on too early.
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

        /// The first one that is due. Of two with the same deadline, it is the one that slept first.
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

    /// Moves the time before any task gets a turn, as on a phone that is busy.
    func jump(by duration: Duration) {
        state.withLock { $0.now = $0.now.advanced(by: duration) }
    }

    /// Wakes everyone who is due, but gives nobody a turn. So something can happen between the end of a sleep
    /// and the work after it, and a cancel comes too late for the sleep.
    func wake(after duration: Duration) {
        jump(by: duration)
        while let sleeper = state.withLock({ $0.wakeNext(until: $0.now) }) { sleeper.continuation.resume() }
    }

    /// A woken task needs one turn, and the timers that it starts need a second one to fall asleep.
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

@MainActor @Suite(.timeLimit(.minutes(1))) struct TestClockTests {
    @Test func movingTheClockWaitsForTasksThatHaveNotSleptYet() async {
        let clock = TestClock()
        var woken: [Int] = []
        for seconds in [3, 1, 2] {
            Task {
                try? await clock.sleep(until: clock.now.advanced(by: .seconds(seconds)), tolerance: nil)
                woken.append(seconds)
            }
        }
        await clock.advance(by: .seconds(2))
        #expect(woken == [1, 2])
        #expect(clock.sleeperCount == 1)
        await clock.advance(by: .seconds(1))
        #expect(woken == [1, 2, 3])
    }

    @Test func aTimerCountsFromTheCallNotFromTheStartOfItsTask() async {
        let clock = TestClock()
        var isOver = false
        _ = clock.after(.seconds(2)) { isOver = true }
        clock.jump(by: .seconds(2))
        await clock.advance(by: .zero)
        #expect(isOver)
    }

    @Test func aCancelledSleeperIsGoneAtOnce() async {
        let clock = TestClock()
        let task = Task { try await clock.sleep(until: clock.now.advanced(by: .seconds(1)), tolerance: nil) }
        await clock.letTasksRun()
        #expect(clock.sleeperCount == 1)
        task.cancel()
        #expect(clock.sleeperCount == 0)
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
