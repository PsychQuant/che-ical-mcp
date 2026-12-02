import Foundation
import XCTest

/// #574: the release procedure in both READMEs and the hint `scripts/build-mcpb.sh` prints after
/// signing. The steps push the tag without forcing, read it back from the named repository with the
/// exact ref names, stop unless its commit is the build SHA, and publish with `--repo` and
/// `--verify-tag`; the commands run in one subshell that stops at the first failure and holds no
/// comment, so a paste into an interactive zsh without `interactivecomments` keeps every check.
/// Each phrase is pinned exactly once in its document (the repo's docs-pin rule). The block was run
/// by hand against a local bare repository (the README says how); it is not run here, since a test
/// may launch a process only through `LaunchedBinary` (`LiveStoreGuardTests`).
final class ReleaseProcedureDocsTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func repoFile(_ relative: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    /// The fenced block that starts with a lone `(` in the per-release flow of `text`.
    private func releaseBlock(in text: String, after heading: String) throws -> String {
        let section = try XCTUnwrap(text.range(of: heading), heading)
        let rest = text[section.upperBound...]
        let open = try XCTUnwrap(rest.range(of: "```bash\n(\n"), "the block")
        let close = try XCTUnwrap(rest[open.upperBound...].range(of: "\n)\n```"), "the end of the block")
        return "(\n" + String(rest[open.upperBound..<close.lowerBound]) + "\n)"
    }

    private func blocks() throws -> (english: String, chinese: String) {
        (try releaseBlock(in: try repoFile("README.md"), after: "**Per-release flow**"),
         try releaseBlock(in: try repoFile("README_zh-TW.md"), after: "**每次發布的流程**"))
    }

    func testTheBlockStopsOnFailureChecksTheTagAndPublishesOnlyAVerifiedTag() throws {
        let (english, chinese) = try blocks()
        for (name, block) in [("README.md", english), ("README_zh-TW.md", chinese)] {
            XCTAssertFalse(block.contains("#"), "\(name): a comment, which an interactive zsh without interactivecomments runs as words")
            for required in ["set -eu\n", "set -o pipefail\n", "URL=https://github.com/PsychQuant/che-ical-mcp.git\n",
                             "test \"$(git rev-parse HEAD)\" = \"$SHA\"\n", "test -z \"$(git status --porcelain)\"\n",
                             "git push --quiet \"$URL\" \"refs/tags/v$V\"\n",
                             "awk -v t=\"refs/tags/v$V\" '$2 == t { c = $1 } $2 == t \"^{}\" { p = $1 } END { print (p != \"\" ? p : c) }'",
                             "--repo PsychQuant/che-ical-mcp --verify-tag"] {
                once(required, in: block, name)
            }
            for gone in ["--target", "--force", "push -f", "origin", "git ls-remote origin"] {
                XCTAssertFalse(block.contains(gone), "\(name): \(gone)")
            }
            let check = "test \"$(tag_commit)\" = \"$SHA\"\n"
            XCTAssertEqual(block.components(separatedBy: check).count - 1, 2, "\(name): the tag is read before and after publishing")
            let order = ["git tag \"v$V\" \"$SHA\"", "make release-signed", "git push", check, "gh release create", "echo \"released"]
            let positions = order.map { block.range(of: $0)?.lowerBound }
            XCTAssertFalse(positions.contains(nil), "\(name): \(order)")
            let found = positions.compactMap { $0 }
            XCTAssertEqual(found, found.sorted(), "\(name): tag, build, push, read, publish, in that order")
            let last = try XCTUnwrap(block.range(of: check, options: .backwards)).lowerBound
            XCTAssertGreaterThan(last, try XCTUnwrap(block.range(of: "gh release create")).lowerBound, "\(name): read again after publishing")
        }
        func withoutPlaceholder(_ block: String) -> String {
            block.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.hasPrefix("SHA=") }.joined(separator: "\n")
        }
        XCTAssertEqual(withoutPlaceholder(english), withoutPlaceholder(chinese), "the two READMEs run the same commands")
    }

    func testTheProseSaysWhatTheBlockChecksAndWhatItDoesNot() throws {
        let english = try repoFile("README.md"), chinese = try repoFile("README_zh-TW.md")
        once("3. Tag that same commit with git, push the tag without forcing, read it back from the remote, and only then publish.", in: english, "README.md")
        once("the block keeps only the lines whose names are exactly the tag's", in: english, "README.md")
        once("so a fork set as `origin` or a `GH_REPO` in the environment does not change where it reads or publishes", in: english, "README.md")
        once("Nothing stops someone with write access from moving the tag between that read and the publication; the read after it shows that.", in: english, "README.md")
        once("so it pastes the same into an interactive zsh without `interactivecomments`", in: english, "README.md")
        once("It has not run against GitHub.", in: english, "README.md")
        once("2. Build in a fresh clone, detached at the commit the release pull request landed as:", in: english, "README.md")
        once("the version lines and the version-history and changelog entries of `README.md`, `README_zh-TW.md` and `plugin/README.md`", in: english, "README.md")
        once("Afterwards `[Unreleased]` holds what the tagged tree did not ship, whenever it was merged:", in: english, "README.md")
        once("The fold's content can come back to `main` through an ordinary pull request; only its ancestry, which makes the tag reachable from `main`, needs a merge commit", in: english, "README.md")
        once("`git merge-base --is-ancestor vX.Y.Z origin/main`", in: english, "README.md")

        once("3. 用 git 在同一個 commit 上打 tag，不強制地 push，從 remote 讀回來，之後才發布。", in: chinese, "README_zh-TW.md")
        once("區塊只取名稱和這個 tag 完全相同的那幾行", in: chinese, "README_zh-TW.md")
        once("所以 `origin` 設成 fork、或環境裡有 `GH_REPO` 時，讀取與發布的地方都不會變", in: chinese, "README_zh-TW.md")
        once("從那次讀取到發布之間，有寫入權限的人仍可以移動這個 tag，沒有東西擋；發布後的那次讀取會看出來。", in: chinese, "README_zh-TW.md")
        once("所以貼進沒開 `interactivecomments` 的互動式 zsh 也一樣", in: chinese, "README_zh-TW.md")
        once("它沒有對 GitHub 跑過。", in: chinese, "README_zh-TW.md")
        once("2. 在新的 clone 裡、detach 到發布 PR 落地的那個 commit 上 build：", in: chinese, "README_zh-TW.md")
        once("的版本號、版本歷史與變更紀錄條目", in: chinese, "README_zh-TW.md")
        once("之後 `[Unreleased]` 放打了 tag 的那棵樹沒有出貨的東西，不論何時合併：", in: chinese, "README_zh-TW.md")
        once("摺疊的內容可以經一般的 pull request 帶回 `main`；需要 merge commit 的只有讓 tag 從 `main` 走得到的祖先關係", in: chinese, "README_zh-TW.md")
        once("`git merge-base --is-ancestor vX.Y.Z origin/main`", in: chinese, "README_zh-TW.md")

        // The texts these replaced: a comment after each check, `--target`, `origin` as the repository read.
        for (name, text) in [("README.md", english), ("README_zh-TW.md", chinese)] {
            for gone in ["git ls-remote origin", "--target <", "git status --porcelain     #", "the version rows of", "Bringing such a fold back needs a merge commit"] {
                XCTAssertFalse(text.contains(gone), "\(name): \(gone)")
            }
        }
        XCTAssertFalse(chinese.contains("的版本列（"), "README_zh-TW.md: the version rows")
    }

    func testTheBuildHintPointsToTheSameSteps() throws {
        let script = try repoFile("scripts/build-mcpb.sh")
        let hint = try XCTUnwrap(script.split(separator: "\n").first { $0.contains("upload alongside binary") }.map(String.init))
        for phrase in ["push the tag without forcing", "<repository URL>", "the line named exactly refs/tags/vX.Y.Z^{} holds an annotated tag's commit",
                       "stop unless that commit is the SHA", "--repo <owner>/<repo> --verify-tag", "README: Per-release flow"] {
            once(phrase, in: hint, "build-mcpb.sh")
        }
        XCTAssertFalse(script.contains("--target"), "build-mcpb.sh: --target")
        XCTAssertFalse(script.contains("git ls-remote origin"), "build-mcpb.sh: origin")
    }
}
