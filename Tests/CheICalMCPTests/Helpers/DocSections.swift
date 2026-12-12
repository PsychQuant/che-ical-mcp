import Foundation

/// #667: parts of a document that a docs test reads, so that a negative pin checks only the
/// section, paragraph or entry its phrase belonged to (a correct sentence added elsewhere later does
/// not fail it). Each answer is nil unless its start occurs exactly once.
enum DocSections {
    /// The text after the whole line `heading` up to the next line that starts with `## `.
    static func section(of text: String, heading: String) -> String? {
        let parts = text.components(separatedBy: "\n" + heading + "\n")
        guard parts.count == 2 else { return nil }
        return parts[1].components(separatedBy: "\n## ").first
    }

    /// The one line of `text` that starts with `start` (the READMEs and the CHANGELOG write each
    /// paragraph, bullet and entry on one line).
    static func line(of text: String, startingWith start: String) -> String? {
        let lines = text.components(separatedBy: "\n").filter { $0.hasPrefix(start) }
        return lines.count == 1 ? lines[0] : nil
    }
}
