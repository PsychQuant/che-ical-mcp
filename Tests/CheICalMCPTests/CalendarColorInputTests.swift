import XCTest
@testable import CheICalMCP

/// #784: a color that is not six hex digits used to set black or another color with a success answer.
final class CalendarColorInputTests: XCTestCase {
    func testSixHexDigitsAreReadWithOrWithoutTheHash() throws {
        let orange = CalendarColorInput(red: 0xFF, green: 0x57, blue: 0x33)
        for text in ["#FF5733", "FF5733", "#ff5733", "ff5733", " #FF5733 ", "FF5733\n"] {
            XCTAssertEqual(try CalendarColorInput.parse(text), orange, text)
        }
        XCTAssertEqual(try CalendarColorInput.parse("#000000"), CalendarColorInput(red: 0, green: 0, blue: 0))
        XCTAssertEqual(try CalendarColorInput.parse("#0A0B0C"), CalendarColorInput(red: 10, green: 11, blue: 12))
    }

    /// The values the issue measured, and shapes near the accepted one.
    func testAnythingElseIsRefusedWithTheFormat() {
        for text in ["red", "blue", "#F53", "#FF5733FF", "rgb(255,0,0)", "", "   ", "#", "##FF5733", "FF5733#",
                     "0xFF5733", "#FF573", "#FF57333", "#GG5733", "#FF 733", "-FF573", "+FF573", "# FF5733",
                     "\u{FF26}\u{FF26}5733", "\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}"] {
            XCTAssertThrowsError(try CalendarColorInput.parse(text), text) { error in
                XCTAssertEqual(error.localizedDescription, ToolError.invalidParameter(CalendarColorInput.message).localizedDescription, text)
            }
        }
        XCTAssertTrue(CalendarColorInput.message.contains("#RRGGBB"))
    }
}
