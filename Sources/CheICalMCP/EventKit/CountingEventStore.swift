import EventKit

/// #328 (PR #413 security review): the manager's store, which counts its own commits. Every save
/// and removal made through it moves `commitCount` in the same synchronous step as the write
/// (`defer`, so a save that throws after the store took the object counts too), whichever writer
/// made it and whatever that writer does next (marks the store stale in a `defer`, records undo
/// after an `await`). `EventKitManager.deleteCalendar(requireEmpty:)` compares the count across its
/// one suspension, so a write committed during it is always seen. The overrides only count; they
/// change nothing about the write (pinned by `CalendarEmptinessTests`). A method EventKit calls
/// from another one is counted twice, which only makes the check refuse more often.
final class CountingEventStore: EKEventStore, @unchecked Sendable {
    /// Read and moved on the manager's actor (the only place this store is written through).
    private let commits = CommitCount()
    var commitCount: Int { commits.value }

    override func save(_ event: EKEvent, span: EKSpan) throws {
        try commits.counting { try super.save(event, span: span) }
    }

    override func save(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        try commits.counting { try super.save(event, span: span, commit: commit) }
    }

    override func remove(_ event: EKEvent, span: EKSpan) throws {
        try commits.counting { try super.remove(event, span: span) }
    }

    override func remove(_ event: EKEvent, span: EKSpan, commit: Bool) throws {
        try commits.counting { try super.remove(event, span: span, commit: commit) }
    }

    override func save(_ reminder: EKReminder, commit: Bool) throws {
        try commits.counting { try super.save(reminder, commit: commit) }
    }

    override func remove(_ reminder: EKReminder, commit: Bool) throws {
        try commits.counting { try super.remove(reminder, commit: commit) }
    }

    override func saveCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        try commits.counting { try super.saveCalendar(calendar, commit: commit) }
    }

    override func removeCalendar(_ calendar: EKCalendar, commit: Bool) throws {
        try commits.counting { try super.removeCalendar(calendar, commit: commit) }
    }

    override func commit() throws {
        try commits.counting { try super.commit() }
    }
}

/// #328: the count of writes a store attempted. `counting` moves it in the same synchronous step as
/// the write, on return and on throw (`defer`), so a write that throws after the store took it counts
/// too. #600 (PR #603 Codex seat M3): a type of its own, so its test needs no store. PR #603 Codex
/// seat r4: a class, not a struct: a mutating method on a stored struct would hold exclusive access to
/// it across the write, and a write EventKit makes from another overridden one (counted twice, above)
/// would then overlap that access and trap, in release too. Here only the increment touches `value`.
/// #591: no `Sendable` conformance: it is held only by `CountingEventStore` (itself unchecked) and
/// moved only on the manager's actor, so nothing sends it across a concurrency boundary.
final class CommitCount {
    private(set) var value = 0

    func counting<T>(_ write: () throws -> T) rethrows -> T {
        defer { value &+= 1 }
        return try write()
    }
}
