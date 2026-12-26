import Foundation
import XCTest

/// The claim behind `CheICalMCPServer.dateFormatter`, not the server itself: one `ISO8601DateFormatter` can be used from
/// many tasks at the same time.
final class ConcurrentDateFormattingTests: XCTestCase {
    func testOneFormatterGivesTheSameAnswersFromManyTasks() async {
        nonisolated(unsafe) let shared = ISO8601DateFormatter()
        shared.formatOptions = [.withInternetDateTime]
        let wrong = await withTaskGroup(of: Int.self) { group in
            for task in 0..<16 {
                group.addTask {
                    (0..<2_000).count { step in
                        let date = Date(timeIntervalSince1970: Double(task * 86_400 + step * 61))
                        let text = shared.string(from: date)
                        return text != date.formatted(.iso8601) || shared.date(from: text) != date
                    }
                }
            }
            return await group.reduce(0, +)
        }
        XCTAssertEqual(wrong, 0)
    }
}
