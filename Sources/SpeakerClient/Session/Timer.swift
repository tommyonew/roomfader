package extension Clock<Duration> {
    /// Does the work once, unless the task is cancelled before. The time counts from this call,
    /// not from the moment when the task gets its turn.
    @MainActor func after(_ delay: Duration, _ work: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        let deadline = now.advanced(by: delay)
        return Task {
            // A sleep ends early only when it is cancelled. It can also be cancelled just after it woke.
            guard (try? await sleep(until: deadline, tolerance: nil)) != nil, !Task.isCancelled else { return }
            work()
        }
    }
}
