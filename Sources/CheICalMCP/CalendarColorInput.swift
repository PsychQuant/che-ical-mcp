import CoreGraphics
import Foundation

/// #784: the `color` argument of `create_calendar` and `update_calendar`: six hex digits, with or
/// without `#`. Any other text used to set black or another color with a success answer, and on an
/// update the color the calendar had was gone. The three-digit CSS form is refused too.
struct CalendarColorInput: Equatable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    static let message = "color must be six hex digits, #RRGGBB, such as #FF5733 (the # may be left out). Nothing was written."

    static func parse(_ text: String) throws -> CalendarColorInput {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = Array((trimmed.hasPrefix("#") ? trimmed.dropFirst() : trimmed[...]).utf8)
        // Checked before `Int(_:radix:)`, which also takes a sign.
        guard digits.count == 6, digits.allSatisfy({ (0x30...0x39).contains($0) || (0x41...0x46).contains($0) || (0x61...0x66).contains($0) }),
              let value = Int(String(decoding: digits, as: UTF8.self), radix: 16) else {
            throw ToolError.invalidParameter(message)
        }
        return CalendarColorInput(red: UInt8(value >> 16), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    var cgColor: CGColor {
        CGColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
    }
}
