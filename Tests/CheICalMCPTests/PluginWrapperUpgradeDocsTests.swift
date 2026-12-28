import XCTest
@testable import CheICalMCP

/// #708, #729, #730, #732: what the texts say about upgrading an install. The wrapper
/// (`plugin/bin/che-ical-mcp-wrapper.sh`; `scripts/tests/plugin-wrapper-test.sh` runs it) has more cases than a user
/// needs to read about, so the READMEs say how to upgrade, what a start does when the version is not there, and how to
/// try again; the wrapper's own line says the rest. Two steps are Claude Code's, not the wrapper's (its documentation,
/// `discover-plugins` and `errors`): it does not update a third-party marketplace's plugins by itself unless auto-update
/// is turned on, and it does not start a plugin's server whose connection failed less than 15 minutes earlier.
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

    /// #729: the three paragraphs on the plugin are compared whole, so a sentence added to them, one that contradicts the
    /// others included, turns this red.
    // spec-example: self-hosted-plugin-marketplace / the READMEs say how an install with the plugin is upgraded
    func testTheParagraphsOnThePluginAreTheWholeOfWhatIsSaid() throws {
        for (file, heading, next, paragraphs) in [
            ("README.md", "### Upgrading an existing install", "`--self-update` is for an install without the plugin", [
                #"**With the plugin** you update the plugin, not the binary: run `claude plugin update che-ical-mcp@che-ical-mcp` (after the `@` goes the marketplace you installed it from), or turn on auto-update for that marketplace in `/plugin`, **Marketplaces** tab; it is off by default. Then restart Claude Code: on that start the wrapper installs the binary of the plugin's version (it checks the download against the release's published SHA-256 first). A binary newer than the plugin's version is kept."#,
                #"If that version is not installed 20 seconds after the wrapper began, the older binary is not started: the server does not start, and the wrapper's error line names the plugin's version, the installed one and the cause. A slow download goes on in the background, so try again a minute or two later; a download that failed begins anew on the next start. In some cases the wrapper starts the installed binary all the same, with a warning that says why: for example while the plugin's release has no binary yet."#,
                #"After a failed start, a restart of Claude Code within 15 minutes does not run the wrapper: Claude Code [skips a plugin's server](https://code.claude.com/docs/en/errors#skipping-connection-recent-failure-cached) whose connection failed less than 15 minutes earlier. To try again sooner, run `/mcp`, select the plugin's server and choose **Reconnect**; otherwise start a new session 15 minutes or more after the failure."#,
            ]),
            ("README_zh-TW.md", "### 升級既有安裝", "`--self-update` 是給沒有用 plugin 的安裝", [
                #"**用 plugin 安裝的**要更新的是 plugin，不是 binary：執行 `claude plugin update che-ical-mcp@che-ical-mcp`（`@` 後面是你安裝時用的 marketplace），或在 `/plugin` 的 **Marketplaces** 分頁為該 marketplace 開啟自動更新（預設關閉）。接著重啟 Claude Code：在那次啟動時 wrapper 會安裝 plugin 版本的 binary（先以 release 發布的 SHA-256 檢查下載的檔案）。比 plugin 版本新的 binary 會保留。"#,
                #"wrapper 開始後 20 秒內沒有裝好那個版本時，不會啟動較舊的 binary：server 不啟動，wrapper 的錯誤訊息會寫出 plugin 的版本、已安裝的版本與原因。下載太慢時會在背景繼續，過一兩分鐘再試；下載失敗時，下次啟動會重新下載。有些情況 wrapper 仍會啟動已安裝的 binary，並印出警告說明原因，例如 plugin 的 release 還沒有 binary 的時候。"#,
                #"啟動失敗後 15 分鐘內重啟 Claude Code 不會執行 wrapper：plugin 的 server 若在 15 分鐘內連線失敗過，Claude Code 會[略過它](https://code.claude.com/docs/en/errors#skipping-connection-recent-failure-cached)。想早點再試，執行 `/mcp`、選這個 plugin 的 server，再選 **Reconnect**；否則在失敗滿 15 分鐘後開新的 session。"#,
            ]),
        ] {
            let section = try XCTUnwrap(subsection(of: try read(file), heading: heading))
            let found = section.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            XCTAssertEqual(Array(found.prefix(3)), paragraphs, file)
            XCTAssertTrue(found.count > 3 && found[3].hasPrefix(next), "\(file): then the install without the plugin")
        }
    }

    /// #730: the help text and the plugin's own guide said the wrapper downloads on a fresh install only.
    // spec-example: self-hosted-plugin-marketplace / the help and the plugin's guide say the same
    func testTheHelpAndThePluginsGuideSayTheSame() throws {
        let help = SourceScan.collapsingWhitespace(AppVersion.helpMessage)
        let start = try XCTUnwrap(help.range(of: "--self-update ")), end = try XCTUnwrap(help.range(of: " --check-event-input ", range: start.upperBound..<help.endIndex))
        XCTAssertEqual(String(help[start.lowerBound..<end.lowerBound]), "--self-update Check GitHub Releases for a newer binary, download and install it at the current binary's path. Use on an install without the plugin. With the plugin, update the plugin instead: at the next start of Claude Code its wrapper installs the plugin's version (#49, #730).")
        XCTAssertFalse(help.contains("fresh"), "nothing else in the help speaks of a fresh install")
        let guide = try read("plugin/CLAUDE.md")
        assertHas("`che-ical-mcp-wrapper.sh` runs on each start: it downloads the notarized binary of the plugin's version from GitHub releases when none is installed or the installed one is older, and keeps a newer one.", guide, "plugin/CLAUDE.md")
        assertHasnt("on first install", guide, "plugin/CLAUDE.md")
    }

    /// #732: the aggregator marketplace no longer lists the plugin, so a command that installs from it fails. No text of
    /// the server or the plugin gives one, as `claude plugin …` or `/plugin …`; the change lists keep what they said.
    // spec-example: self-hosted-plugin-marketplace / no text installs from the aggregator
    func testNoTextInstallsFromTheAggregator() throws {
        let root = try repoRoot(), install = #"(?<!un)install +che-ical-mcp@psychquant-claude-plugins"#
        var texts = ["README.md", "README_zh-TW.md", "mcpb/README.md", "mcpb/manifest.json"].map { root.appendingPathComponent($0) }
        for folder in ["Sources", "plugin"] {
            let files = try XCTUnwrap(FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: [.isRegularFileKey]))
            for case let file as URL in files where try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true && file.lastPathComponent != "CHANGELOG.md" {
                texts.append(file)
            }
        }
        XCTAssertGreaterThan(texts.count, 100)
        for file in texts {
            let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            XCTAssertNil(text.range(of: install, options: .regularExpression), file.path)
        }
        XCTAssertNotNil("/plugin install che-ical-mcp@psychquant-claude-plugins".range(of: install, options: .regularExpression))
        for file in ["README.md", "README_zh-TW.md"] { assertHas("claude plugin uninstall che-ical-mcp@psychquant-claude-plugins", try read(file), file) }
    }
}
