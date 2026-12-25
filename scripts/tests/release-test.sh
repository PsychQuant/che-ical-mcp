#!/bin/bash
# Tests for scripts/release.sh, the release script of the README's per-release flow (#629).
#
# The script takes the version, the full SHA and a notes file; refuses bad values before anything
# else; makes a fresh clone detached at the SHA; checks the five version files at that SHA; then
# tags, builds, checks every upload file, pushes without forcing, reads the tag back from the named
# repository, publishes with --repo and --verify-tag, and reads the tag again. --resume finishes a
# run whose push went through. Each case runs the real script against a local bare repository:
# a throwaway GIT_CONFIG_GLOBAL maps the script's fixed GitHub URL to it (url.<path>.insteadOf),
# so the script has no test hook. `make` and `gh` are stubs found first on PATH, and `git` is a
# wrapper around the real one; nothing reaches GitHub and nothing is built.
# Run: bash scripts/tests/release-test.sh
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RELEASE="$SCRIPT_DIR/../release.sh"
URL=https://github.com/PsychQuant/che-ical-mcp.git

# macOS sets TMPDIR with a trailing slash; drop it so the paths the script prints (from $PWD) match ours.
TMP_ROOT=${TMPDIR:-/tmp}; TMP_ROOT=${TMP_ROOT%/}
TMP=$(mktemp -d "$TMP_ROOT/release-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0
ok()  { echo "✓ $1"; PASS=$((PASS+1)); }
bad() { echo "✗ $1"; FAIL=$((FAIL+1)); }

[ -f "$RELEASE" ] || { bad "scripts/release.sh exists"; echo; echo "$PASS passed, $FAIL failed"; exit 1; }

REMOTE="$TMP/remote.git"
export GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL="$TMP/gitconfig"
cat > "$GIT_CONFIG_GLOBAL" <<EOF
[user]
	name = t
	email = t@example.invalid
[init]
	defaultBranch = main
[url "$REMOTE"]
	insteadOf = $URL
EOF
unset GIT_DIR GIT_WORK_TREE GH_REPO

# The source tree: the five version files and the .gitignore of the build products.
# version_tree <dir> <swift> <plist> <manifest> <plugin> <marketplace>
version_tree() {
    local d="$1"
    mkdir -p "$d/Sources/CheICalMCP" "$d/mcpb/server" "$d/plugin/.claude-plugin" "$d/.claude-plugin"
    printf 'enum AppVersion {\n    static let current = "%s"\n}\n' "$2" > "$d/Sources/CheICalMCP/Version.swift"
    printf '<plist>\n<dict>\n\t<key>CFBundleVersion</key>\n\t<string>%s</string>\n</dict>\n</plist>\n' "$3" > "$d/Sources/CheICalMCP/Info.plist"
    printf '{\n  "name": "che-ical-mcp",\n  "version": "%s"\n}\n' "$4" > "$d/mcpb/manifest.json"
    printf '{\n  "name": "che-ical-mcp",\n  "version": "%s"\n}\n' "$5" > "$d/plugin/.claude-plugin/plugin.json"
    printf '{\n  "name": "m",\n  "plugins": [\n    {"name": "other", "version": "9.9.9"},\n    {"name": "che-ical-mcp", "version": "%s"}\n  ]\n}\n' "$6" > "$d/.claude-plugin/marketplace.json"
    printf 'mcpb/server/*\n!mcpb/server/.gitkeep\nmcpb/*.mcpb\nmcpb/*.mcpb.sha256\n' > "$d/.gitignore"
    : > "$d/mcpb/server/.gitkeep"
}

SRC="$TMP/src"
git init -q --bare "$REMOTE"
git init -q "$SRC"
# commit <branch> <message> <5 versions> → prints the commit's SHA; pushes it to the remote as <branch>.
commit() {
    local branch="$1" msg="$2"; shift 2
    git -C "$SRC" checkout -q --orphan "tmp-$branch" 2>/dev/null || git -C "$SRC" checkout -q -B "tmp-$branch"
    git -C "$SRC" rm -rq --cached . 2>/dev/null; rm -rf "${SRC:?}"/{Sources,mcpb,plugin,.claude-plugin,.gitignore}
    version_tree "$SRC" "$@"
    git -C "$SRC" add -A
    git -C "$SRC" commit -q -m "$msg"
    git -C "$SRC" push -q "$REMOTE" "HEAD:refs/heads/$branch"
    git -C "$SRC" rev-parse HEAD
}
GOOD=$(commit main "release 1.2.0" 1.2.0 1.2.0 1.2.0 1.2.0 1.2.0)
OTHER=$(commit other "something else" 1.2.0 1.2.0 1.2.0 1.2.0 1.2.0)
BAD_SWIFT=$(commit bad-swift "swift" 1.1.0 1.2.0 1.2.0 1.2.0 1.2.0)
BAD_PLIST=$(commit bad-plist "plist" 1.2.0 1.1.0 1.2.0 1.2.0 1.2.0)
BAD_MANIFEST=$(commit bad-manifest "manifest" 1.2.0 1.2.0 1.1.0 1.2.0 1.2.0)
BAD_PLUGIN=$(commit bad-plugin "plugin" 1.2.0 1.2.0 1.2.0 1.1.0 1.2.0)
BAD_MARKET=$(commit bad-market "marketplace" 1.2.0 1.2.0 1.2.0 1.2.0 1.1.0)

# Stubs. Every call is logged to $CALLS as one line.
#  make: only `make release-signed`; writes the four upload files of the version in Version.swift,
#    each .sha256 file holding the SHA-256 of its file as build-mcpb.sh writes it, or fewer with
#    STUB_MAKE=no-mcpb; fails with STUB_MAKE=fail; with STUB_MAKE=race pushes a tag v<version>
#    naming $OTHER to the remote first (someone else's tag reaching the remote during the build);
#    with STUB_MAKE=dirty changes a tracked file; with STUB_MAKE=badsum writes a .sha256 file that
#    does not match; with STUB_MAKE=interrupt it is interrupted. It logs whether the remote held the
#    tag when the build ran.
#  gh: `release create <tag> <files...> --repo R --verify-tag --notes-file F` is refused unless
#    --verify-tag is given and the remote has the tag (as GitHub does); it records the release in
#    $STATE and logs its arguments. STUB_GH=fail refuses it; STUB_GH=move publishes, then moves the
#    remote tag to $OTHER; with STUB_GH=interrupt it is interrupted before it publishes.
#    STUB_GH=draft records the release as a draft and fails (gh creates a release with files as a
#    draft, uploads them, then publishes it; an upload cut off, with the cleanup also lost, leaves
#    the draft); STUB_GH=lost publishes and then fails (the answer lost on the way back).
#    `release view <tag> --repo R` succeeds when the release is recorded; with `--json isDraft
#    --jq .isDraft` it prints true or false.
#  git: the real git, except that STUB_GIT=push-lost lets a push reach the remote and then exits 128
#    (a connection that drops before the answer), and STUB_GIT=read-lost fails `git ls-remote` once
#    a release is recorded (a network error at the read after publishing).
#  Interrupted: the stub sends $STUB_SIG to the script and to itself, as Ctrl-C sends SIGINT to every
#    process in the foreground. Run this test in the foreground: a script started with `&` ignores SIGINT.
mkdir -p "$TMP/stub" "$TMP/state"
cat > "$TMP/stub/make" <<'EOF'
#!/bin/bash
[ "$*" = release-signed ] || { echo "make stub: unexpected arguments: $*" >&2; exit 2; }
v=$(sed -n 's/^ *static let current = "\(.*\)"$/\1/p' Sources/CheICalMCP/Version.swift)
had=$(git --git-dir="$STUB_REMOTE" rev-parse -q --verify "refs/tags/v$v" >/dev/null && echo yes || echo no)
echo "make release-signed remote-tag-before-build=$had head=$(git rev-parse HEAD)" >> "$CALLS"
case "${STUB_MAKE:-ok}" in
    fail) echo "make stub: build failed" >&2; exit 1 ;;
    race) git --git-dir="$STUB_REMOTE" update-ref "refs/tags/v$v" "$STUB_OTHER" ;;
    interrupt) kill -"$STUB_SIG" "$PPID"; kill -"$STUB_SIG" $$ ;;
esac
mkdir -p mcpb/server
echo bin > mcpb/server/CheICalMCP
shasum -a 256 mcpb/server/CheICalMCP | awk '{print $1}' > mcpb/server/CheICalMCP.sha256
if [ "${STUB_MAKE:-ok}" != no-mcpb ]; then
    echo pkg > "mcpb/che-ical-mcp-$v.mcpb"
    shasum -a 256 "mcpb/che-ical-mcp-$v.mcpb" | awk '{print $1}' > "mcpb/che-ical-mcp-$v.mcpb.sha256"
fi
case "${STUB_MAKE:-ok}" in
    dirty) echo changed >> Sources/CheICalMCP/Info.plist ;;
    badsum) echo 0000 > "mcpb/che-ical-mcp-$v.mcpb.sha256" ;;
esac
EOF
cat > "$TMP/stub/gh" <<'EOF'
#!/bin/bash
echo "gh $*" >> "$CALLS"
[ "${1:-}" = release ] || { echo "gh stub: unexpected: $*" >&2; exit 2; }
sub="$2" tag="$3"; shift 3
repo="" verify="" notes="" json="" jq=""
while [ $# -gt 0 ]; do
    case "$1" in
        --repo) repo="$2"; shift ;;
        --verify-tag) verify=1 ;;
        --notes-file) notes="$2"; shift ;;
        --json) json="$2"; shift ;;
        --jq) jq="$2"; shift ;;
        --notes|-n|--target|-F) echo "gh stub: $1 not expected" >&2; exit 2 ;;
    esac
    shift
done
[ "$repo" = PsychQuant/che-ical-mcp ] || { echo "gh stub: --repo is '$repo'" >&2; exit 2; }
case "$sub" in
    view)
        [ -f "$STUB_STATE/release-$tag" ] || { echo "release not found" >&2; exit 1; }
        if [ -n "$json" ]; then
            [ "$json:$jq" = isDraft:.isDraft ] || { echo "gh stub: --json $json --jq $jq not expected" >&2; exit 2; }
            if [ -f "$STUB_STATE/draft-$tag" ]; then echo true; else echo false; fi
        fi ;;
    create)
        [ "${STUB_GH:-ok}" = fail ] && { echo "gh stub: HTTP 502" >&2; exit 1; }
        [ "${STUB_GH:-ok}" = interrupt ] && { kill -"$STUB_SIG" "$PPID"; kill -"$STUB_SIG" $$; }
        [ -n "$verify" ] || { echo "gh stub: no --verify-tag" >&2; exit 2; }
        git --git-dir="$STUB_REMOTE" rev-parse -q --verify "refs/tags/$tag" >/dev/null \
            || { echo "tag $tag doesn't exist in the repo, aborting due to --verify-tag" >&2; exit 1; }
        [ -f "$notes" ] || { echo "gh stub: no notes file" >&2; exit 2; }
        cp "$notes" "$STUB_STATE/release-$tag"
        [ "${STUB_GH:-ok}" = draft ] && { : > "$STUB_STATE/draft-$tag"; echo "gh stub: upload failed: connection reset by peer" >&2; exit 1; }
        [ "${STUB_GH:-ok}" = lost ] && { echo "gh stub: HTTP 502 after publishing" >&2; exit 1; }
        [ "${STUB_GH:-ok}" = move ] && git --git-dir="$STUB_REMOTE" update-ref "refs/tags/$tag" "$STUB_OTHER"
        exit 0 ;;
    *) exit 2 ;;
esac
EOF
cat > "$TMP/stub/git" <<'EOF'
#!/bin/bash
case "${STUB_GIT:-ok}:$1" in
    push-lost:push) "$STUB_REAL_GIT" "$@"; echo "fatal: the remote end hung up unexpectedly" >&2; exit 128 ;;
    read-lost:ls-remote)
        for f in "$STUB_STATE"/release-*; do [ -f "$f" ] && { echo "fatal: unable to access: Could not resolve host" >&2; exit 128; }; done ;;
esac
exec "$STUB_REAL_GIT" "$@"
EOF
REAL_GIT=$(command -v git)
/bin/chmod u+x "$TMP/stub/make" "$TMP/stub/gh" "$TMP/stub/git"
printf 'Fixes: the calendar\x27s apostrophes.\n' > "$TMP/notes.md"
printf '<release notes>\n' > "$TMP/placeholder.md"
printf 'v1.2.0\n\n<發布說明>\n' > "$TMP/placeholder-zh.md"
printf '  \n\n' > "$TMP/blank.md"
printf 'Notes in a file whose name has an apostrophe and a space.\n' > "$TMP/it's notes.md"

remote_tag() { git --git-dir="$REMOTE" rev-parse -q --verify "refs/tags/v$1^{commit}" 2>/dev/null; }
reset_remote() { git --git-dir="$REMOTE" for-each-ref --format='%(refname)' refs/tags | while read -r r; do git --git-dir="$REMOTE" update-ref -d "$r"; done; rm -f "$TMP"/state/*; }

# run <work dir> [VAR=value...] -- <script arguments> → sets OUT, RC; the work dir is the cwd.
N=0
run() {
    local dir="$1"; shift
    local envs=()
    while [ "$1" != -- ]; do envs+=("$1"); shift; done; shift
    mkdir -p "$dir"
    : > "$TMP/calls"
    OUT=$(cd "$dir" && env PATH="$TMP/stub:$PATH" CALLS="$TMP/calls" STUB_REMOTE="$REMOTE" STUB_STATE="$TMP/state" \
        STUB_OTHER="$OTHER" STUB_REAL_GIT="$REAL_GIT" ${envs[@]+"${envs[@]}"} bash "$RELEASE" "$@" 2>&1) && RC=0 || RC=$?
    CALLED=$(cat "$TMP/calls")
}
fresh() { N=$((N+1)); reset_remote; W="$TMP/w$N"; }

# 1. A clean run publishes the release, in order: build before the push, push before the
#    publication, --repo and --verify-tag named, the notes passed as a file.
#    A tag named x/refs/tags/v1.2.0 on another commit, which `git ls-remote` also prints for the
#    pattern refs/tags/v1.2.0, is not read as the release tag.
fresh
git --git-dir="$REMOTE" update-ref refs/tags/x/refs/tags/v1.2.0 "$OTHER"
run "$W" GH_REPO=someone/fork -- 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -eq 0 ] && [[ "$OUT" == *"released v1.2.0 at $GOOD"* ]]; then ok "a clean run publishes"
else bad "a clean run publishes — rc=$RC: $OUT"; fi
[ "$(remote_tag 1.2.0)" = "$GOOD" ] && ok "the remote tag names the SHA" || bad "the remote tag names the SHA — $(remote_tag 1.2.0)"
[[ "$CALLED" == *"make release-signed remote-tag-before-build=no head=$GOOD"* ]] \
    && ok "the build runs at the SHA, before the tag is pushed" || bad "the build runs at the SHA, before the tag is pushed — $CALLED"
create=$(grep '^gh release create' <<<"$CALLED")
[[ "$create" == "gh release create v1.2.0 mcpb/server/CheICalMCP mcpb/server/CheICalMCP.sha256 mcpb/che-ical-mcp-1.2.0.mcpb mcpb/che-ical-mcp-1.2.0.mcpb.sha256 --repo PsychQuant/che-ical-mcp --verify-tag --notes-file "* ]] \
    && ok "it publishes the four files with --repo and --verify-tag (a GH_REPO does not move it)" || bad "it publishes the four files with --repo and --verify-tag — $create"
cmp -s "$TMP/state/release-v1.2.0" "$TMP/notes.md" && ok "the notes are published as written" || bad "the notes are published as written"
[ "$(git -C "$W/che-ical-mcp-release-1.2.0" rev-parse HEAD)" = "$GOOD" ] && ok "the clone is detached at the SHA" || bad "the clone is detached at the SHA"
# Once the tag has read back after publishing, no hint follows the success line (STAGE=finished).
[ "$(printf '%s\n' "$OUT" | tail -n 1)" = "released v1.2.0 at $GOOD" ] && ok "a clean run ends with the success line, no hint after it" \
    || bad "a clean run ends with the success line, no hint after it — $OUT"

# 2. Bad arguments stop before anything is cloned, read or built, each with its own message, and the
#    work directory stays empty: no clone under any name (a version v1.2.0 or 1.2 would make
#    che-ical-mcp-release-v1.2.0 or che-ical-mcp-release-1.2 if the check were gone).
for entry in "the SHA must be the full 40-character commit SHA|1.2.0 ${GOOD:0:12} $TMP/notes.md" \
            "the version must be X.Y.Z (no leading v), not 'v1.2.0'|v1.2.0 $GOOD $TMP/notes.md" \
            "the version must be X.Y.Z (no leading v), not '1.2'|1.2 $GOOD $TMP/notes.md" \
            "usage: |1.2.0 $GOOD" "no notes file|1.2.0 $GOOD $TMP/missing.md" "is blank|1.2.0 $GOOD $TMP/blank.md" \
            "still holds the placeholder|1.2.0 $GOOD $TMP/placeholder.md" "still holds the placeholder|1.2.0 $GOOD $TMP/placeholder-zh.md"; do
    want="${entry%%|*}" args="${entry#*|}"
    fresh
    # shellcheck disable=SC2086
    run "$W" -- $args
    if [ $RC -ne 0 ] && [[ "$OUT" == *"$want"* ]] && [ -z "$(ls -A "$W")" ] && [ -z "$CALLED" ] && [ -z "$(remote_tag 1.2.0)" ]; then
        ok "refused before anything: ${args//$TMP\//}"
    else bad "refused before anything: ${args//$TMP\//} — rc=$RC calls=$CALLED: $OUT"; fi
done

# 2b. A notes file whose name starts with '-', given as a relative path, is read as a file, not as
#     an option of grep: the placeholder in it is found.
fresh
mkdir -p "$W"
cp "$TMP/placeholder.md" "$W/-notes.md"
run "$W" -- 1.2.0 "$GOOD" -notes.md
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: the notes file $W/-notes.md still holds the placeholder"* ]] && [ -z "$CALLED" ] \
    && ok "a notes file named -notes.md is read as a file" || bad "a notes file named -notes.md is read as a file — rc=$RC: $OUT"

# 3. A version file that does not say V stops before the tag: nothing tagged, built or pushed.
for pair in "Version.swift:$BAD_SWIFT" "Info.plist:$BAD_PLIST" "mcpb/manifest.json:$BAD_MANIFEST" \
            "plugin/.claude-plugin/plugin.json:$BAD_PLUGIN" ".claude-plugin/marketplace.json:$BAD_MARKET"; do
    file="${pair%%:*}" sha="${pair#*:}"
    fresh
    run "$W" -- 1.2.0 "$sha" "$TMP/notes.md"
    if [ $RC -ne 0 ] && [[ "$OUT" == *"stop: "*"$file"*"1.1.0"* ]] && [ -z "$CALLED" ] && [ -z "$(remote_tag 1.2.0)" ] \
        && [ -z "$(git -C "$W/che-ical-mcp-release-1.2.0" tag)" ]; then
        ok "$file saying another version stops before the tag"
    else bad "$file saying another version stops before the tag — rc=$RC calls=$CALLED: $OUT"; fi
done
fresh
run "$W" -- 1.2.1 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [ -z "$CALLED" ] && [ -z "$(remote_tag 1.2.1)" ] && ok "a V the files do not say stops before the tag" \
    || bad "a V the files do not say stops before the tag — rc=$RC: $OUT"

# 4. An unknown SHA stops at the checkout.
fresh
run "$W" -- 1.2.0 0123456789abcdef0123456789abcdef01234567 "$TMP/notes.md"
[ $RC -ne 0 ] && [ -z "$CALLED" ] && [ -z "$(remote_tag 1.2.0)" ] && ok "a SHA the repository does not have stops" \
    || bad "a SHA the repository does not have stops — rc=$RC: $OUT"

# 5. A build that leaves no .mcpb stops before the push; the hint says nothing was pushed.
fresh
run "$W" STUB_MAKE=no-mcpb -- 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -ne 0 ] && [[ "$OUT" == *"stop: mcpb/che-ical-mcp-1.2.0.mcpb was not built"* ]] && [ -z "$(remote_tag 1.2.0)" ] \
    && ! grep -q '^gh' <<<"$CALLED"; then ok "a missing upload file stops before the push"
else bad "a missing upload file stops before the push — rc=$RC: $OUT"; fi
[[ "$OUT" == *"This run pushed nothing"*"che-ical-mcp-release-1.2.0"* ]] && ok "the hint says to remove the clone and run again" \
    || bad "the hint says to remove the clone and run again — $OUT"
fresh
run "$W" STUB_MAKE=fail -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [ -z "$(remote_tag 1.2.0)" ] && ! grep -q '^gh' <<<"$CALLED" && ok "a failed build stops before the push" \
    || bad "a failed build stops before the push — rc=$RC: $OUT"
fresh
run "$W" STUB_MAKE=dirty -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: the clone has changes"* ]] && [ -z "$(remote_tag 1.2.0)" ] && ! grep -q '^gh' <<<"$CALLED" \
    && ok "a build that changes a tracked file stops before the push" || bad "a build that changes a tracked file stops before the push — rc=$RC: $OUT"
fresh
run "$W" STUB_MAKE=badsum -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: mcpb/che-ical-mcp-1.2.0.mcpb.sha256 does not hold the SHA-256 of mcpb/che-ical-mcp-1.2.0.mcpb"* ]] \
    && [ -z "$(remote_tag 1.2.0)" ] && ! grep -q '^gh' <<<"$CALLED" \
    && ok "a .sha256 file that does not match stops before the push" || bad "a .sha256 file that does not match stops before the push — rc=$RC: $OUT"

# 6. A tag already on the remote, or a clone directory left by an earlier run, stops before the clone.
fresh
git --git-dir="$REMOTE" update-ref refs/tags/v1.2.0 "$OTHER"
run "$W" -- 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -ne 0 ] && [[ "$OUT" == *"stop: "*"v1.2.0"*"$OTHER"* ]] && [ ! -e "$W/che-ical-mcp-release-1.2.0" ] && [ -z "$CALLED" ] \
    && [ "$(remote_tag 1.2.0)" = "$OTHER" ]; then ok "a tag already on the remote stops before the clone"
else bad "a tag already on the remote stops before the clone — rc=$RC: $OUT"; fi
# A stop in the checking stage also says whether the run pushed the tag.
[[ "$OUT" == *"This run pushed nothing and made no clone."* ]] && ok "a stop before the clone says that the run pushed nothing" \
    || bad "a stop before the clone says that the run pushed nothing — $OUT"
fresh
mkdir -p "$W/che-ical-mcp-release-1.2.0"
run "$W" -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: "*"che-ical-mcp-release-1.2.0"* ]] && [ -z "$CALLED" ] && [ -z "$(remote_tag 1.2.0)" ] \
    && ok "an existing clone directory stops the run" || bad "an existing clone directory stops the run — rc=$RC: $OUT"
[[ "$OUT" == *"already exists, and the remote has no tag v1.2.0"* ]] && [ -d "$W/che-ical-mcp-release-1.2.0" ] \
    && ok "with no remote tag, the stop at an existing directory says so and leaves it" || bad "with no remote tag, the stop at an existing directory says so — $OUT"
# A directory left by a run that pushed the tag is what --resume needs: the stop says to run
# --resume and not to remove it.
fresh
run "$W" STUB_GH=fail -- 1.2.0 "$GOOD" "$TMP/notes.md"
run "$W" -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"already exists, and the remote tag v1.2.0 names $GOOD: an earlier run pushed it. Do not remove the directory, which --resume needs"* ]] \
    && [[ "$OUT" == *"--resume 1.2.0 $GOOD $TMP/notes.md"* ]] && [ -d "$W/che-ical-mcp-release-1.2.0/.git" ] && [ -z "$CALLED" ] \
    && ok "a rerun at the directory of a run that pushed the tag says to use --resume, not to remove it" \
    || bad "a rerun at the directory of a run that pushed the tag says to use --resume, not to remove it — rc=$RC: $OUT"

# 7. A tag that reaches the remote during the build makes the plain push fail: no release, and the
#    other tag is left where it was (no force).
fresh
run "$W" STUB_MAKE=race -- 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -ne 0 ] && [ "$(remote_tag 1.2.0)" = "$OTHER" ] && ! grep -q '^gh' <<<"$CALLED"; then ok "a tag pushed during the build stops the push, not forced"
else bad "a tag pushed during the build stops the push, not forced — rc=$RC tag=$(remote_tag 1.2.0): $OUT"; fi

# 8. A tag moved between the push and the read stops before the publication (a post-receive hook
#    of the bare repository moves it); a tag moved after the publication is reported by the
#    second read.
fresh
printf '#!/bin/sh\ngit update-ref refs/tags/v1.2.0 %s\n' "$OTHER" > "$REMOTE/hooks/post-receive"
/bin/chmod u+x "$REMOTE/hooks/post-receive"
run "$W" -- 1.2.0 "$GOOD" "$TMP/notes.md"
rm -f "$REMOTE/hooks/post-receive"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: the remote tag v1.2.0 does not name $GOOD (read: '$OTHER')"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "a tag moved after the push is caught before publishing" || bad "a tag moved after the push is caught before publishing — rc=$RC: $OUT"
[[ "$OUT" == *"The push of v1.2.0 to $URL went through, but the tag did not read back as $GOOD. Find out where it points"*"before you run"*"--resume."* ]] \
    && [[ "$OUT" != *"and names $GOOD"* ]] \
    && ok "the hint says the tag did not read back as the SHA, not that it names it" \
    || bad "the hint says the tag did not read back as the SHA, not that it names it — $OUT"
fresh
run "$W" STUB_GH=move -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: after publishing, the remote tag v1.2.0 does not name $GOOD"* ]] \
    && ok "a tag moved after publishing is caught" || bad "a tag moved after publishing is caught — rc=$RC: $OUT"
[[ "$OUT" == *"its tag no longer names $GOOD"* ]] && [[ "$OUT" != *"--resume"* ]] && ok "after publishing, the hint says the tag moved and does not offer --resume" \
    || bad "after publishing, the hint says the tag moved and does not offer --resume — $OUT"

# 9. A failed publication after the push: the hint names --resume, and --resume publishes from the
#    clone without cloning, tagging, building or pushing again.
#    The notes file's name holds an apostrophe and a space; the hint quotes it so it can be pasted.
fresh
run "$W" STUB_GH=fail -- 1.2.0 "$GOOD" "$TMP/it's notes.md"
if [ $RC -ne 0 ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ] && [ ! -f "$TMP/state/release-v1.2.0" ] \
    && [[ "$OUT" == *"--resume 1.2.0 $GOOD $(printf %q "$TMP/it's notes.md")"* ]]; then ok "a failed publication leaves the tag and names --resume, the notes path quoted"
else bad "a failed publication leaves the tag and names --resume, the notes path quoted — rc=$RC: $OUT"; fi
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/it's notes.md"
if [ $RC -eq 0 ] && [[ "$OUT" == *"released v1.2.0 at $GOOD"* ]] && [ -f "$TMP/state/release-v1.2.0" ] \
    && ! grep -q '^make' <<<"$CALLED" && [ "$(printf '%s\n' "$OUT" | tail -n 1)" = "released v1.2.0 at $GOOD" ]; then
    ok "--resume publishes without building again, and nothing follows the success line"
else bad "--resume publishes without building again, and nothing follows the success line — rc=$RC calls=$CALLED: $OUT"; fi
grep -q '^gh release view v1.2.0 --repo PsychQuant/che-ical-mcp' <<<"$CALLED" && [[ "$CALLED" == *"--verify-tag"* ]] \
    && ok "--resume looks for a release first and publishes with --verify-tag" || bad "--resume looks for a release first — $CALLED"

# 10. --resume refuses when a release exists, when the clone is not at the SHA or has changes, when
#     an upload file is gone, when the remote has no tag or one naming another commit, and when
#     there is no clone.
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: "*"release v1.2.0 already exists"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when the release exists" || bad "--resume stops when the release exists — rc=$RC: $OUT"
rm -f "$TMP/state/release-v1.2.0"
echo changed >> "$W/che-ical-mcp-release-1.2.0/Sources/CheICalMCP/Version.swift"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && ! grep -q '^gh release create' <<<"$CALLED" && ok "--resume stops when the clone has changes" \
    || bad "--resume stops when the clone has changes — rc=$RC: $OUT"
git -C "$W/che-ical-mcp-release-1.2.0" checkout -q -- .
rm "$W/che-ical-mcp-release-1.2.0/mcpb/che-ical-mcp-1.2.0.mcpb"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"was not built"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when an upload file is gone" || bad "--resume stops when an upload file is gone — rc=$RC: $OUT"
echo other > "$W/che-ical-mcp-release-1.2.0/mcpb/che-ical-mcp-1.2.0.mcpb"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: mcpb/che-ical-mcp-1.2.0.mcpb.sha256 does not hold the SHA-256"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when an upload file does not match its .sha256" || bad "--resume stops when an upload file does not match its .sha256 — rc=$RC: $OUT"
echo pkg > "$W/che-ical-mcp-release-1.2.0/mcpb/che-ical-mcp-1.2.0.mcpb"
git -C "$W/che-ical-mcp-release-1.2.0" checkout -q --detach "$OTHER"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: HEAD is not $GOOD"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when the clone is not at the SHA" || bad "--resume stops when the clone is not at the SHA — rc=$RC: $OUT"
[[ "$OUT" == *"This --resume run pushed nothing and published nothing."* ]] && ok "a --resume check that stops says that the run pushed nothing" \
    || bad "a --resume check that stops says that the run pushed nothing — $OUT"
git -C "$W/che-ical-mcp-release-1.2.0" checkout -q --detach "$GOOD"
git --git-dir="$REMOTE" update-ref -d refs/tags/v1.2.0
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: the remote has no tag v1.2.0"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when the remote has no tag" || bad "--resume stops when the remote has no tag — rc=$RC: $OUT"
git --git-dir="$REMOTE" update-ref refs/tags/v1.2.0 "$OTHER"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: the remote tag v1.2.0 names $OTHER, not $GOOD"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume stops when the remote tag names another commit" || bad "--resume stops when the remote tag names another commit — rc=$RC: $OUT"
run "$TMP/elsewhere" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: "*"che-ical-mcp-release-1.2.0"* ]] && [ -z "$CALLED" ] \
    && ok "--resume stops where there is no clone" || bad "--resume stops where there is no clone — rc=$RC: $OUT"

# 11. An annotated remote tag (as a global tag.gpgSign makes, or one made by hand) is read by its
#     ^{} line: --resume publishes when that line names the SHA.
fresh
run "$W" STUB_GH=fail -- 1.2.0 "$GOOD" "$TMP/notes.md"
git --git-dir="$REMOTE" tag -f -a -m "v1.2.0" v1.2.0 "$GOOD" >/dev/null
[ "$(git --git-dir="$REMOTE" cat-file -t refs/tags/v1.2.0)" = tag ] || bad "the remote tag is annotated"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [[ "$OUT" == *"released v1.2.0 at $GOOD"* ]] && [ -f "$TMP/state/release-v1.2.0" ] \
    && ok "--resume reads an annotated remote tag by its ^{} line" || bad "--resume reads an annotated remote tag by its ^{} line — rc=$RC: $OUT"

# 12. An interrupt ends the script with no failed command, so the exit code the EXIT trap sees is 0;
#     the hint is printed all the same: nothing pushed during the build, --resume during the
#     publication. The signal, not a failed command, ends the run (128 + 2 for INT, + 15 for TERM).
for sig in INT:130 TERM:143; do
    fresh
    run "$W" STUB_MAKE=interrupt STUB_SIG="${sig%:*}" -- 1.2.0 "$GOOD" "$TMP/notes.md"
    [ $RC -eq "${sig#*:}" ] && [[ "$OUT" == *"This run pushed nothing. Remove $W/che-ical-mcp-release-1.2.0"* ]] && [ -z "$(remote_tag 1.2.0)" ] \
        && ok "SIG${sig%:*} during the build says that nothing was pushed" || bad "SIG${sig%:*} during the build says that nothing was pushed — rc=$RC: $OUT"
    fresh
    run "$W" STUB_GH=interrupt STUB_SIG="${sig%:*}" -- 1.2.0 "$GOOD" "$TMP/notes.md"
    [ $RC -eq "${sig#*:}" ] && [[ "$OUT" == *"The tag v1.2.0 is on $URL and names $GOOD."*"--resume 1.2.0 $GOOD $TMP/notes.md"* ]] \
        && [ "$(remote_tag 1.2.0)" = "$GOOD" ] && [ ! -f "$TMP/state/release-v1.2.0" ] \
        && ok "SIG${sig%:*} during the publication names --resume" || bad "SIG${sig%:*} during the publication names --resume — rc=$RC: $OUT"
done

# 13. A push that reaches the remote but reports an error: the hint does not say that nothing was
#     pushed, but to read the tag first, and --resume publishes from the clone.
fresh
run "$W" STUB_GIT=push-lost -- 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -ne 0 ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ] && ! grep -q '^gh' <<<"$CALLED" && [[ "$OUT" != *"This run pushed nothing"* ]] \
    && [[ "$OUT" == *"The push of v1.2.0 to $URL did not report success"*"git ls-remote $URL refs/tags/v1.2.0 'refs/tags/v1.2.0^{}'"*"--resume 1.2.0 $GOOD $TMP/notes.md"*"remove $W/che-ical-mcp-release-1.2.0"* ]]; then
    ok "a push that landed but reported an error says to read the tag first"
else bad "a push that landed but reported an error says to read the tag first — rc=$RC: $OUT"; fi
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [ -f "$TMP/state/release-v1.2.0" ] && ok "--resume publishes after such a push" || bad "--resume publishes after such a push — rc=$RC: $OUT"

# 14. A read after publishing that fails is not reported as a moved tag.
fresh
run "$W" STUB_GIT=read-lost -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [ -f "$TMP/state/release-v1.2.0" ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ] \
    && [[ "$OUT" == *"stop: after publishing, the remote tag v1.2.0 could not be read"* ]] \
    && [[ "$OUT" == *"The release v1.2.0 is published on PsychQuant/che-ical-mcp, but its tag was not read back"* ]] \
    && [[ "$OUT" != *"no longer names"* ]] && [[ "$OUT" != *"--resume"* ]] \
    && ok "a failed read after publishing is not reported as a moved tag" || bad "a failed read after publishing is not reported as a moved tag — rc=$RC: $OUT"

# 15a. --resume checks the version files too: a clone left for 1.1.0 at a commit whose files say
#      1.2.0, with upload files for 1.1.0 and a remote tag v1.1.0, stops before publishing.
fresh
git clone -q "$REMOTE" "$W/che-ical-mcp-release-1.1.0" && git -C "$W/che-ical-mcp-release-1.1.0" checkout -q --detach "$GOOD"
( cd "$W/che-ical-mcp-release-1.1.0" && mkdir -p mcpb/server && echo bin > mcpb/server/CheICalMCP && echo pkg > mcpb/che-ical-mcp-1.1.0.mcpb \
    && for f in mcpb/server/CheICalMCP mcpb/che-ical-mcp-1.1.0.mcpb; do shasum -a 256 "$f" | awk '{print $1}' > "$f.sha256"; done )
git --git-dir="$REMOTE" update-ref refs/tags/v1.1.0 "$GOOD"
run "$W" -- --resume 1.1.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: Sources/CheICalMCP/Version.swift says '1.2.0', not 1.1.0"* ]] && ! grep -q '^gh release create' <<<"$CALLED" \
    && [ ! -f "$TMP/state/release-v1.1.0" ] && ok "--resume stops when the version files do not say V" \
    || bad "--resume stops when the version files do not say V — rc=$RC calls=$CALLED: $OUT"

# 15b. A publication that fails again under --resume names --resume again (STAGE=pushed in publish).
fresh
run "$W" STUB_GH=fail -- 1.2.0 "$GOOD" "$TMP/notes.md"
run "$W" STUB_GH=fail -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"The tag v1.2.0 is on $URL and names $GOOD."*"--resume 1.2.0 $GOOD $TMP/notes.md"* ]] && [[ "$OUT" != *"pushed nothing"* ]] \
    && ok "a failed publication under --resume names --resume again" || bad "a failed publication under --resume names --resume again — rc=$RC: $OUT"

# 15c. An upload cut off can leave a draft release. The hint says so; --resume finds the draft and
#      stops with the command that deletes it and keeps the tag; once it is gone, --resume publishes.
fresh
run "$W" STUB_GH=draft -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [ -f "$TMP/state/draft-v1.2.0" ] && [[ "$OUT" == *"--resume 1.2.0 $GOOD $TMP/notes.md"* ]] && [[ "$OUT" == *"draft release"* ]] \
    && ok "a publication that leaves a draft names --resume and the draft" || bad "a publication that leaves a draft names --resume and the draft — rc=$RC: $OUT"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
if [ $RC -ne 0 ] && [[ "$OUT" == *"stop: a draft release v1.2.0 exists on PsychQuant/che-ical-mcp"* ]] \
    && [[ "$OUT" == *"gh release delete v1.2.0 --repo PsychQuant/che-ical-mcp --yes"* ]] && [[ "$OUT" == *"without --cleanup-tag"* ]] \
    && grep -q '^gh release view v1.2.0 --repo PsychQuant/che-ical-mcp --json isDraft --jq .isDraft$' <<<"$CALLED" \
    && ! grep -q '^gh release create' <<<"$CALLED" && [ -f "$TMP/state/draft-v1.2.0" ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ]; then
    ok "--resume at a draft release stops and says how to clear it"
else bad "--resume at a draft release stops and says how to clear it — rc=$RC calls=$CALLED: $OUT"; fi
rm -f "$TMP/state/release-v1.2.0" "$TMP/state/draft-v1.2.0"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [ -f "$TMP/state/release-v1.2.0" ] && [ ! -f "$TMP/state/draft-v1.2.0" ] && [[ "$OUT" == *"released v1.2.0 at $GOOD"* ]] \
    && ok "--resume publishes once the draft is gone" || bad "--resume publishes once the draft is gone — rc=$RC: $OUT"

# 15d. gh publishes and its answer is lost: --resume finds the published release, and its stop says
#      that the remote tag, read in the same run, names the SHA.
fresh
run "$W" STUB_GH=lost -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [ -f "$TMP/state/release-v1.2.0" ] && [[ "$OUT" == *"--resume"* ]] \
    && ok "a publication whose answer is lost names --resume" || bad "a publication whose answer is lost names --resume — rc=$RC: $OUT"
run "$W" -- --resume 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -ne 0 ] && [[ "$OUT" == *"stop: a published release v1.2.0 already exists on PsychQuant/che-ical-mcp, and the remote tag v1.2.0 names $GOOD (read by this run)"* ]] \
    && ! grep -q '^gh release create' <<<"$CALLED" \
    && ok "--resume at a published release reports the tag it read" || bad "--resume at a published release reports the tag it read — rc=$RC: $OUT"

# 15e. A CDPATH or a GIT_DIR in the environment does not move the work: the script makes its clone
#      in the directory it was started from and works there, not in a directory named in CDPATH
#      or in the repository GIT_DIR names.
fresh
mkdir -p "$TMP/decoy$N"
git clone -q "$REMOTE" "$TMP/decoy$N/che-ical-mcp-release-1.2.0" && git -C "$TMP/decoy$N/che-ical-mcp-release-1.2.0" checkout -q --detach "$GOOD"
run "$W" CDPATH="$TMP/decoy$N" -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [ -f "$W/che-ical-mcp-release-1.2.0/mcpb/che-ical-mcp-1.2.0.mcpb" ] && [ ! -e "$TMP/decoy$N/che-ical-mcp-release-1.2.0/mcpb/che-ical-mcp-1.2.0.mcpb" ] \
    && [ -z "$(git -C "$TMP/decoy$N/che-ical-mcp-release-1.2.0" tag)" ] \
    && ok "a CDPATH does not move the work to another directory" || bad "a CDPATH does not move the work to another directory — rc=$RC: $OUT"
fresh
git init -q --bare "$TMP/other$N.git"
run "$W" GIT_DIR="$TMP/other$N.git" -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [ "$(git -C "$W/che-ical-mcp-release-1.2.0" rev-parse HEAD 2>/dev/null)" = "$GOOD" ] \
    && [ -z "$(git --git-dir="$TMP/other$N.git" for-each-ref)" ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ] \
    && ok "a GIT_DIR does not move the work to another repository" || bad "a GIT_DIR does not move the work to another repository — rc=$RC: $OUT"

# 15f. With tag.gpgSign set (here for this run only, with a gpg that fails and an editor that
#      fails), the tag is still made lightweight, without signing or an editor.
fresh
run "$W" GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=tag.gpgSign GIT_CONFIG_VALUE_0=true GIT_CONFIG_KEY_1=gpg.program GIT_CONFIG_VALUE_1=false \
    GIT_EDITOR=false -- 1.2.0 "$GOOD" "$TMP/notes.md"
[ $RC -eq 0 ] && [ "$(git --git-dir="$REMOTE" cat-file -t refs/tags/v1.2.0 2>/dev/null)" = commit ] && [ "$(remote_tag 1.2.0)" = "$GOOD" ] \
    && ok "with tag.gpgSign the tag is still lightweight" || bad "with tag.gpgSign the tag is still lightweight — rc=$RC: $OUT"

# 15. The script's text: no forced push, and the release is made by gh only after the push.
text=$(cat "$RELEASE")
if grep -Eq -- 'push[^|;&]*(--force|-f( |$)|\+refs)' <<<"$text"; then bad "the script never forces a push"; else ok "the script never forces a push"; fi
[[ "$text" != *"--target"* ]] && ok "the script never lets gh create the tag (--target)" || bad "the script never lets gh create the tag (--target)"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
