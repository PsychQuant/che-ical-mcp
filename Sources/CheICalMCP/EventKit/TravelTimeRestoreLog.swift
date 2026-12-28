import EventKit
import Foundation

/// #714: the travel times one undo writes back, so that its answer can say which of them did not take. The write goes
/// through an undocumented key (`EventTravelTime`) and can fail without an error, or be dropped by the store. Each entry
/// is read again after the undo's saves, off the refreshed event.
///
/// Each value is read once, the first time it is asked for after its event was saved, and that result is used for all
/// that follows from it: whether a move's copy is removed, and what the answer says.
///
/// One log for one undo, carried by a task-local as the write lease is, so the places that write a snapshot
/// (`EventSnapshot.apply`, `applyRestoring`) need no new parameter. Used on the event manager's actor only; the lock is
/// for the compiler.
final class TravelTimeRestoreLog: @unchecked Sendable {
    @TaskLocal static var current: TravelTimeRestoreLog?

    private struct Entry {
        let seconds: Double
        let read: () -> Double?
        var readBack: Bool?
    }

    private let lock = NSLock()
    private var entries: [Entry] = []

    /// An event is to have `seconds`; `read` gives what it holds, nil when it cannot be read. What the write itself
    /// answered is not kept: the value read after the save says whether the travel time is there.
    func wrote(_ seconds: Double, read: @escaping () -> Double?) {
        lock.withLock { entries.append(Entry(seconds: seconds, read: read)) }
    }

    /// How many were written so far, so one member of a batch can ask about its own.
    var count: Int { lock.withLock { entries.count } }

    /// The travel times that do not read back, in the order they were written, from the `since`-th on. Compared to the
    /// whole second and by the minutes the tools show, as the post-state guard does. One that cannot be read counts as
    /// not back, a clearing too: a snapshot holds a travel time only where this Mac reads the field.
    func unconfirmed(since: Int = 0) -> [Double] {
        lock.withLock {
            entries.indices.dropFirst(since).compactMap { index in
                let entry = entries[index]
                let back = entry.readBack ?? entry.read().map { EventTravelTime.same($0, entry.seconds) } ?? false
                entries[index].readBack = back
                return back ? nil : entry.seconds
            }
        }
    }

    /// Whether a travel time the current undo wrote, from the `since`-th on, does not read back.
    static func missing(since: Int) -> Bool { !(current?.unconfirmed(since: since).isEmpty ?? true) }

    /// `text` with what the undo's answer adds; `text` itself when every travel time reads back.
    static func answer(_ text: String, unconfirmed: [Double]) -> String {
        guard !unconfirmed.isEmpty else { return text }
        let minutes = unconfirmed.map { EventTravelTime.minutes($0).map(String.init) ?? "?" }
        let note = unconfirmed.count == 1
            ? "The restored event's travel time (\(minutes[0]) minutes) did not read back after the save, so it may not be restored: check it in Calendar."
            : "The travel times of \(unconfirmed.count) restored events (\(minutes.joined(separator: ", ")) minutes) did not read back after the save, so they may not be restored: check them in Calendar."
        return text + (text.hasSuffix(".") ? " " : ". ") + note
    }

    /// Runs one undo and adds to its answer the travel times that did not read back, also when it restored what it could
    /// of a batch (`restore_available`, #287: a success that arrives as `UndoBatchKeptUnavailable`). Any other undo that
    /// throws keeps its own text.
    nonisolated(nonsending) static func reporting(_ undo: () async throws -> String) async throws -> String {
        let log = TravelTimeRestoreLog()
        do {
            let text = try await TravelTimeRestoreLog.$current.withValue(log) { try await undo() }
            return TravelTimeRestoreLog.answer(text, unconfirmed: log.unconfirmed())
        } catch let kept as UndoBatchKeptUnavailable {
            throw UndoBatchKeptUnavailable(kept: kept.kept, restored: kept.restored,
                                           message: TravelTimeRestoreLog.answer(kept.message, unconfirmed: log.unconfirmed()))
        }
    }
}

extension EventTravelTime {
    /// Writes `seconds` as part of an undo when the event does not have it, and notes it for the answer. A value the event
    /// has before the save is noted too, since the save can lose it; only no travel time that stays none is not.
    static func restore(_ seconds: Double, to event: EKEvent) {
        let differs = self.seconds(of: event) != seconds
        guard differs || seconds != 0 else { return }
        if differs { write(seconds, to: event) }
        TravelTimeRestoreLog.current?.wrote(seconds) { event.refresh() ? Self.seconds(of: event) : nil }
    }
}

extension EventKitManager {
    /// `TravelTimeRestoreLog.reporting`, for an undo that runs on this actor.
    func reportingTravelTimes(_ undo: () async throws -> String) async throws -> String {
        try await TravelTimeRestoreLog.reporting(undo)
    }
}
