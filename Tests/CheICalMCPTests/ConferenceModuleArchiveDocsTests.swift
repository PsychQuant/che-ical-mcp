import XCTest

/// #580: `add-conference-module` is archived. Its spec is the canonical `conference-module` spec, its
/// requirement on `event-source-archiving` is applied there once, the plugin's contract names the
/// canonical path only, and the archived metadata carries no e-mail. Each phrase is pinned once (the
/// repo's docs-pin rule).
final class ConferenceModuleArchiveDocsTests: XCTestCase {
    private let archived = "openspec/changes/archive/2026-12-02-add-conference-module"

    private func repoFile(_ relative: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    func testTheSpecsHoldTheArchivedChange() throws {
        let module = try repoFile("openspec/specs/conference-module/spec.md")
        once("### Requirement: The umbrella is one multi-day all-day event", in: module, "conference-module")
        let archiving = try repoFile("openspec/specs/event-source-archiving/spec.md")
        once("### Requirement: A conference program is archived through the conference module", in: archiving, "event-source-archiving")
        XCTAssertThrowsError(try repoFile("openspec/changes/add-conference-module/proposal.md"))
        XCTAssertFalse(try repoFile(archived + "/.openspec.yaml").contains("@"))
    }

    func testTheContractNamesTheCanonicalSpec() throws {
        let contract = try repoFile("plugin/rules/modules/conference.md")
        once("Normative source: the `conference-module` spec (`openspec/specs/conference-module/spec.md`)", in: contract, "conference.md")
        XCTAssertNil(contract.range(of: "openspec/changes/add-conference-module"))
    }
}
