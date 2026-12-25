import XCTest

/// #708: both READMEs said the plugin wrapper downloads on fresh installs only and does not replace an existing
/// binary, and told plugin users to upgrade by hand. The wrapper (`plugin/bin/che-ical-mcp-wrapper.sh`, #483)
/// replaces a binary older than the plugin's version, keeps a newer one, and since #703 does not start an older
/// one it could not replace (`scripts/tests/plugin-wrapper-test.sh`: cases `older`, `newer`, `download fails`,
/// `slow download`). While the pinned tag answers 404 it installs the newest release when that is newer
/// (`fallback`) and otherwise runs the installed one (`gap`, `older latest`). An installed binary that reports
/// no version is started also when the download fails (`unreadable, download fails`).
/// Two steps are Claude Code's, not the wrapper's (its documentation, `discover-plugins` and `errors`): it does
/// not update a third-party marketplace's plugins by itself unless auto-update is turned on, and it does not
/// start a plugin's server whose connection failed less than 15 minutes earlier.
/// These pins keep the install note and the upgrade section of both files saying so.
final class PluginWrapperUpgradeDocsTests: XCTestCase {
    private func repoRoot() throws -> URL {
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) { return dir }
            dir.deleteLastPathComponent()
        }
        throw XCTSkip("package root not found")
    }

    private func read(_ relative: String) throws -> String {
        try String(contentsOf: try repoRoot().appendingPathComponent(relative), encoding: .utf8)
    }

    /// The text after the whole line `heading` up to the next `### ` or `## ` heading; nil unless the heading
    /// occurs exactly once.
    private func subsection(of text: String, heading: String) -> String? {
        let parts = text.components(separatedBy: "\n" + heading + "\n")
        guard parts.count == 2 else { return nil }
        var body: [String] = []
        for line in parts[1].components(separatedBy: "\n") {
            if line.hasPrefix("## ") || line.hasPrefix("### ") { break }
            body.append(line)
        }
        return body.joined(separator: "\n")
    }

    private func assertHas(_ needle: String, _ text: String, _ what: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(text.contains(needle), "\(what) must say `\(needle)`", file: file, line: line)
    }

    private func assertHasnt(_ needle: String, _ text: String, _ what: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(text.contains(needle), "\(what) still says `\(needle)`", file: file, line: line)
    }

    func testTheEnglishUpgradeSectionSaysTheWrapperInstallsThePluginsVersion() throws {
        let text = try read("README.md")
        let section = try XCTUnwrap(subsection(of: text, heading: "### Upgrading an existing install"),
                                    "README.md has one `### Upgrading an existing install` section")
        let what = "README.md's upgrade section"
        assertHasnt("**fresh**", section, what)
        assertHasnt("does not replace an existing binary", section, what)
        // Auto-update is off by default for this marketplace: the plugin's update is a step of the user's.
        assertHasnt("there is no step of your own", section, what)
        assertHas("run `claude plugin update che-ical-mcp@che-ical-mcp`", section, what)
        assertHas("turn on auto-update for that marketplace in `/plugin`, **Marketplaces** tab; it is off by default", section, what)
        assertHas("after the plugin is updated, restart Claude Code", section, what)
        assertHas("the wrapper installs the binary of the plugin's version", section, what)
        assertHas("A binary newer than the plugin's version is kept.", section, what)
        assertHas("the older binary is not started", section, what)
        // The 20 s cap on this start's own download is the commonest failure (#708 verify).
        assertHas("this start's own download not finishing within 20 s", section, what)
        assertHas("it goes on in the background, and the next start finds the new binary", section, what)
        // A restart within 15 minutes of the failed start does not run the wrapper.
        assertHas("a restart of Claude Code within 15 minutes does not run the wrapper", section, what)
        assertHas("run `/mcp`, select the plugin's server and choose **Reconnect**", section, what)
        // A 404 on the pinned tag leads to the newest release, installed when newer (`download()`).
        assertHasnt("While the plugin's release has no binary yet, the installed one runs with a warning.", section, what)
        assertHas("the wrapper looks up the newest release and installs it if it is newer than the installed binary; otherwise the installed one runs with a warning", section, what)
        assertHas("ships an older version than the plugin's, or a binary that reports no version", section, what)
        assertHas("An installed binary that reports no version is started even when the plugin's version cannot be installed", section, what)
        assertHas("`--self-update` is for an install without the plugin", section, what)
    }

    func testTheChineseUpgradeSectionSaysTheWrapperInstallsThePluginsVersion() throws {
        let text = try read("README_zh-TW.md")
        let section = try XCTUnwrap(subsection(of: text, heading: "### 升級既有安裝"),
                                    "README_zh-TW.md has one `### 升級既有安裝` section")
        let what = "README_zh-TW.md's upgrade section"
        assertHasnt("**全新安裝**", section, what)
        assertHasnt("**不會**取代既有 binary", section, what)
        assertHasnt("不需要自己動手", section, what)
        assertHas("執行 `claude plugin update che-ical-mcp@che-ical-mcp`", section, what)
        assertHas("在 `/plugin` 的 **Marketplaces** 分頁為該 marketplace 開啟自動更新（預設關閉）", section, what)
        assertHas("plugin 更新後重啟 Claude Code", section, what)
        assertHas("wrapper 就會安裝 plugin 版本的 binary", section, what)
        assertHas("比 plugin 版本新的 binary 會保留。", section, what)
        assertHas("不會啟動較舊的 binary", section, what)
        assertHas("這次啟動自己的下載在 20 秒內沒有完成", section, what)
        assertHas("下載會在背景繼續，下次啟動就會找到新的 binary", section, what)
        assertHas("啟動失敗後 15 分鐘內重啟 Claude Code 不會執行 wrapper", section, what)
        assertHas("執行 `/mcp`、選這個 plugin 的 server，再選 **Reconnect**", section, what)
        assertHasnt("plugin 的 release 還沒有 binary 時，會帶著警告執行已安裝的版本。", section, what)
        assertHas("wrapper 會查最新的 release，若比已安裝的 binary 新就安裝它；否則帶著警告執行已安裝的版本", section, what)
        assertHas("附的是比 plugin 舊的版本，或是回報不出版本的 binary", section, what)
        assertHas("已安裝的 binary 回報不出版本時，即使 plugin 的版本裝不上也會啟動", section, what)
        assertHas("`--self-update` 是給沒有用 plugin 的安裝", section, what)
    }

    func testTheInstallNotesSayTheWrapperReplacesAnOlderBinary() throws {
        let en = try read("README.md")
        assertHasnt("on first use if it isn't already there", en, "README.md")
        let enNote = try XCTUnwrap(DocSections.line(of: en, startingWith: "- On each start the wrapper checks `~/bin/CheICalMCP`"),
                                   "README.md's plugin install note")
        assertHas("reports an older one, and keeps a newer one", enNote, "README.md's plugin install note")

        let zh = try read("README_zh-TW.md")
        assertHasnt("首次使用時，若 `~/bin/CheICalMCP` 不存在會自動下載", zh, "README_zh-TW.md")
        let zhNote = try XCTUnwrap(DocSections.line(of: zh, startingWith: "- Plugin wrapper 每次啟動都會檢查 `~/bin/CheICalMCP`"),
                                   "README_zh-TW.md's plugin install note")
        assertHas("回報較舊的版本時下載該版本，較新的則保留", zhNote, "README_zh-TW.md's plugin install note")
    }
}
