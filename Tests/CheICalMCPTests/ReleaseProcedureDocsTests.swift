import Foundation
import XCTest

/// #574, #629: the release procedure in both READMEs, `scripts/release.sh` that runs it, and the hint
/// `scripts/build-mcpb.sh` prints after signing. The script pushes the tag without forcing, reads it
/// back from the named repository with the exact ref names, stops unless its commit is the build SHA,
/// and publishes with `--repo` and `--verify-tag`; it checks the five version files before tagging
/// and every upload file before pushing (#629). Each phrase is pinned exactly once in its document
/// (the repo's docs-pin rule). The script's behaviour is tested by `scripts/tests/release-test.sh`
/// against a local bare repository with `make` and `gh` replaced (a CI step); it is not run here,
/// since a test may launch a process only through `LaunchedBinary` (`LiveStoreGuardTests`).
final class ReleaseProcedureDocsTests: XCTestCase {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()

    private func repoFile(_ relative: String) throws -> String {
        try String(contentsOf: Self.root.appendingPathComponent(relative), encoding: .utf8)
    }

    private func once(_ phrase: String, in text: String, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(text.components(separatedBy: phrase).count - 1, 1, "\(name): \(phrase)", file: file, line: line)
    }

    func testTheReadmesRunTheScriptWhichKeepsTheOrder() throws {
        let english = try repoFile("README.md"), chinese = try repoFile("README_zh-TW.md")
        once("```bash\npath/to/che-ical-mcp/scripts/release.sh X.Y.Z <full SHA of the commit the release pull request landed as> release-notes.md\n```",
             in: english, "README.md")
        once("```bash\npath/to/che-ical-mcp/scripts/release.sh X.Y.Z <發布 PR 落地的那個 commit 的完整 SHA> release-notes.md\n```",
             in: chinese, "README_zh-TW.md")
        // #629: the pasted block is gone; the script is the one way the steps run.
        for (name, text) in [("README.md", english), ("README_zh-TW.md", chinese)] {
            for gone in ["```bash\n(\nset -eu", "NOTES='", "tag_commit()", "interactivecomments"] {
                XCTAssertFalse(text.contains(gone), "\(name): \(gone)")
            }
        }

        let script = try repoFile("scripts/release.sh")
        for required in ["\nset -euo pipefail\n", "\nURL=https://github.com/PsychQuant/che-ical-mcp.git\n", "\nREPO=PsychQuant/che-ical-mcp\n",
                         "FILES=(mcpb/server/CheICalMCP mcpb/server/CheICalMCP.sha256 \"mcpb/che-ical-mcp-$V.mcpb\" \"mcpb/che-ical-mcp-$V.mcpb.sha256\")\n",
                         "awk -v t=\"refs/tags/$TAG\" '$2 == t { c = $1 } $2 == t \"^{}\" { p = $1 } END { print (p != \"\" ? p : c) }'",
                         "\n    gh release create \"$TAG\" \"${FILES[@]}\" --repo \"$REPO\" --verify-tag --notes-file \"$NOTES\"\n",
                         "\n    got=$(tag_commit) || stop \"after publishing, the remote tag $TAG could not be read\"\n    [[ \"$got\" == \"$SHA\" ]] || { STAGE=moved; stop \"after publishing, the remote tag $TAG does not name $SHA (read: '$got')\"; }\n",
                         "\n    draft=$(gh release view \"$TAG\" --repo \"$REPO\" --json isDraft --jq .isDraft 2>/dev/null) || draft=\"\"\n",
                         "\nunset CDPATH GIT_DIR GIT_WORK_TREE ",
                         "\ngit push --quiet \"$URL\" \"refs/tags/$TAG\"\n",
                         "sum=$(shasum -a 256 \"${f%.sha256}\" | awk '{ print $1 }')\n",
                         "but the tag did not read back as $SHA. Find out where it points"] {
            once(required, in: script, "scripts/release.sh")
        }
        for gone in ["--force", "--target", "git ls-remote origin", "--notes \"", "|| true"] {
            XCTAssertFalse(script.contains(gone), "scripts/release.sh: \(gone)")
        }
        // The first run: arguments, no tag yet, clone, HEAD and versions, tag, build, files, push, read, publish.
        let order = ["\n[[ \"$SHA\" =~ ^[0-9a-f]{40}$ ]]", "\nremote=$(tag_commit)\n[[ -z \"$remote\" ]]", "\ngit clone --quiet \"$URL\" \"$DIR\"\n",
                     "\ngit checkout --quiet --detach \"$SHA\"\ncheck_head\ncheck_versions\ngit -c tag.gpgSign=false tag \"$TAG\" \"$SHA\"\nmake release-signed\ncheck_head\ncheck_files\nSTAGE=pushing\ngit push",
                     "\nSTAGE=pushed-unread\ngot=$(tag_commit) || got=\"\"\n[[ \"$got\" == \"$SHA\" ]] || stop \"the remote tag $TAG does not name $SHA (read: '$got')\"\nSTAGE=pushed\npublish\n"]
        let positions = order.map { script.range(of: $0)?.lowerBound }
        XCTAssertFalse(positions.contains(nil), "scripts/release.sh: \(order)")
        let found = positions.compactMap { $0 }
        XCTAssertEqual(found, found.sorted(), "scripts/release.sh: arguments, remote tag, clone, versions, tag, build, files, push, read, publish")

        let workflow = try repoFile(".github/workflows/test.yml")
        once("run: bash scripts/tests/release-test.sh\n", in: workflow, "test.yml")
    }

    func testTheProseSaysWhatTheScriptChecksAndWhatItDoesNot() throws {
        let english = try repoFile("README.md"), chinese = try repoFile("README_zh-TW.md")
        once("3. Tag that same commit with git, push the tag without forcing, read it back from the remote, and only then publish.", in: english, "README.md")
        once("the script keeps only the lines whose names are exactly the tag's", in: english, "README.md")
        once("so a fork set as `origin` or a `GH_REPO` in the environment does not change where it reads or publishes", in: english, "README.md")
        once("Nothing stops someone with write access from moving the tag between that read and the publication; the read after it shows that.", in: english, "README.md")
        once("Tag protection for `v*` tags (a repository rule) would close that gap; it is a repository setting and the maintainer's decision (#629).", in: english, "README.md")
        once("It has not run against GitHub.", in: english, "README.md")
        // #629: the script checks the five version files before the tag and the built files before the push, takes the notes from a file, and resumes after the push.
        once("Before it tags anything, it checks that the five version files at that commit say `X.Y.Z`:", in: english, "README.md")
        once("before it pushes the tag, it checks that the build left every file it uploads, since `make release-signed` ends with exit 0 and no `.mcpb` when the `mcpb` CLI is not installed.", in: english, "README.md")
        once("the notes are published as written, from the file (`--notes-file`)", in: english, "README.md")
        once("When a step after the clone and before the push fails, the run pushed nothing and says so: remove the `che-ical-mcp-release-X.Y.Z` it made and run it again.", in: english, "README.md")
        once("do not remove a `che-ical-mcp-release-X.Y.Z` it found there, which may be the clone an earlier run left for `--resume`", in: english, "README.md")
        once("so an upload that is cut off can leave a draft release: `--resume` stops at a draft with the command that deletes it and keeps the tag", in: english, "README.md")
        once("It makes a lightweight tag with `git -c tag.gpgSign=false tag`", in: english, "README.md")
        once("When a step after the push fails, the tag is on the remote: run the same command with `--resume`, from the same directory.", in: english, "README.md")
        once("stops when a release `vX.Y.Z` already exists (`gh release view`)", in: english, "README.md")
        once("When the push went through but the read right after it did not give the SHA, the script says so: find out where the tag points before you run `--resume`.", in: english, "README.md")
        once("and on the way out, also when it is interrupted (Ctrl-C), it says whether its run pushed the tag.", in: english, "README.md")
        once("When the push itself reports an error, the tag may have reached the remote all the same: read it before you remove anything, and use `--resume` when it names the SHA.", in: english, "README.md")
        once("When that read itself fails, for example on a network error, the release is out and the script says only that the tag was not read back:", in: english, "README.md")
        once("and that each `.sha256` file holds the `shasum -a 256` of the file it names.", in: english, "README.md")
        once("2. Build in a fresh clone, detached at the commit the release pull request landed as:", in: english, "README.md")
        once("the version lines and the version-history and changelog entries of `README.md`, `README_zh-TW.md` and `plugin/README.md`", in: english, "README.md")
        once("Afterwards `[Unreleased]` holds what the tagged tree did not ship, whenever it was merged:", in: english, "README.md")
        once("The fold's content can come back to `main` through an ordinary pull request; only its ancestry, which makes the tag reachable from `main`, needs a merge commit", in: english, "README.md")
        once("`git merge-base --is-ancestor vX.Y.Z origin/main`", in: english, "README.md")

        once("3. 用 git 在同一個 commit 上打 tag，不強制地 push，從 remote 讀回來，之後才發布。", in: chinese, "README_zh-TW.md")
        once("script 只取名稱和這個 tag 完全相同的那幾行", in: chinese, "README_zh-TW.md")
        once("所以 `origin` 設成 fork、或環境裡有 `GH_REPO` 時，讀取與發布的地方都不會變", in: chinese, "README_zh-TW.md")
        once("從那次讀取到發布之間，有寫入權限的人仍可以移動這個 tag，沒有東西擋；發布後的那次讀取會看出來。", in: chinese, "README_zh-TW.md")
        once("`v*` tag 的保護（repository 規則）可以補上這個缺口；那是 repository 的設定，由維護者決定（#629）。", in: chinese, "README_zh-TW.md")
        once("它沒有對 GitHub 跑過。", in: chinese, "README_zh-TW.md")
        once("打 tag 之前，它檢查那個 commit 的五個版本檔都寫 `X.Y.Z`：", in: chinese, "README_zh-TW.md")
        once("push tag 之前，它檢查 build 留下了每一個要上傳的檔案", in: chinese, "README_zh-TW.md")
        once("發布說明從檔案照寫的內容發出去（`--notes-file`）", in: chinese, "README_zh-TW.md")
        once("clone 之後、push 之前的某一步失敗時，這次沒有 push 任何東西，script 也會這樣說：刪掉它建的 `che-ical-mcp-release-X.Y.Z` 再跑一次。", in: chinese, "README_zh-TW.md")
        once("不要刪掉它在那裡找到的 `che-ical-mcp-release-X.Y.Z`，那可能是先前某次執行留給 `--resume` 的 clone", in: chinese, "README_zh-TW.md")
        once("所以上傳中斷時可能留下一個草稿 release：`--resume` 遇到草稿會停下，並給出刪掉草稿、保留 tag 的指令", in: chinese, "README_zh-TW.md")
        once("它用 `git -c tag.gpgSign=false tag` 打輕量 tag", in: chinese, "README_zh-TW.md")
        once("push 之後的某一步失敗時，tag 已經在 remote 上：在同一個目錄用 `--resume` 跑同一行指令。", in: chinese, "README_zh-TW.md")
        once("`vX.Y.Z` 的 release 已經存在時停下（`gh release view`）", in: chinese, "README_zh-TW.md")
        once("push 成功、但緊接著的那次讀取沒有讀到那個 SHA 時，script 會這樣說：先查清楚 tag 指著哪裡，再用 `--resume`。", in: chinese, "README_zh-TW.md")
        once("結束時它會說明這次有沒有 push tag，被中斷（Ctrl-C）時也一樣。", in: chinese, "README_zh-TW.md")
        once("push 這一步本身回報錯誤時，tag 仍可能已經到了 remote：刪掉任何東西之前先讀 tag，它指著那個 SHA 時用 `--resume`。", in: chinese, "README_zh-TW.md")
        once("那次讀取本身失敗時（例如網路錯誤），release 已經發出去，script 只會說沒有讀回 tag：", in: chinese, "README_zh-TW.md")
        once("而且每個 `.sha256` 檔寫的是它所對應檔案的 `shasum -a 256`。", in: chinese, "README_zh-TW.md")
        once("2. 在新的 clone 裡、detach 到發布 PR 落地的那個 commit 上 build：", in: chinese, "README_zh-TW.md")
        once("的版本號、版本歷史與變更紀錄條目", in: chinese, "README_zh-TW.md")
        once("之後 `[Unreleased]` 放打了 tag 的那棵樹沒有出貨的東西，不論何時合併：", in: chinese, "README_zh-TW.md")
        once("摺疊的內容可以經一般的 pull request 帶回 `main`；需要 merge commit 的只有讓 tag 從 `main` 走得到的祖先關係", in: chinese, "README_zh-TW.md")
        once("`git merge-base --is-ancestor vX.Y.Z origin/main`", in: chinese, "README_zh-TW.md")

        // The texts these replaced: a comment after each check, `--target`, `origin` as the repository read,
        // and (#629) the pasted block's recovery, which said no release exists after any failure past the push.
        for (name, text) in [("README.md", english), ("README_zh-TW.md", chinese)] {
            for gone in ["git ls-remote origin", "--target <", "git status --porcelain     #", "the version rows of", "Bringing such a fold back needs a merge commit",
                         "the tag is on the remote and no release exists", "paste the block without", "Replace the values of `SHA`",
                         "卻沒有 release。不要從頭再跑一次區塊", "換掉 `SHA`、`V` 與 `NOTES`",
                         "When a step before the push fails", "is not blank and is not the placeholder", "也不是範例文字", "\npush 之前的某一步失敗時"] {
                XCTAssertFalse(text.contains(gone), "\(name): \(gone)")
            }
        }
        XCTAssertFalse(chinese.contains("的版本列（"), "README_zh-TW.md: the version rows")
    }

    func testTheBuildHintPointsToTheSameSteps() throws {
        let script = try repoFile("scripts/build-mcpb.sh")
        let hint = try XCTUnwrap(script.split(separator: "\n").first { $0.contains("upload alongside binary") }.map(String.init))
        for phrase in ["scripts/release.sh X.Y.Z <full SHA> <notes file> runs these steps from a fresh clone",
                       "push the tag without forcing", "<repository URL>", "the line named exactly refs/tags/vX.Y.Z^{} holds an annotated tag's commit",
                       "stop unless that commit is the SHA", "--repo <owner>/<repo> --verify-tag", "README: Per-release flow",
                       "and read the tag again after publishing"] {
            once(phrase, in: hint, "build-mcpb.sh")
        }
        XCTAssertFalse(script.contains("--target"), "build-mcpb.sh: --target")
        XCTAssertFalse(script.contains("git ls-remote origin"), "build-mcpb.sh: origin")
    }
}
