#!/bin/bash
# release.sh X.Y.Z <full SHA> <notes file>
# release.sh --resume X.Y.Z <full SHA> <notes file>
#
# Cuts a release of PsychQuant/che-ical-mcp in the order of the README's per-release flow (#629),
# so the order is run, not only written down. Run it from the directory that should hold the
# release clone (not from inside a checkout); it makes `che-ical-mcp-release-X.Y.Z` there.
#
# A run stops at the first command or check that fails (a check prints a line starting `stop:`):
#   1. the arguments: X.Y.Z (with an optional -suffix), a full 40-character SHA, and a notes file
#      that exists, is not blank and does not hold `<release notes>` or `<發布說明>` (the
#      placeholders of the block the READMEs used to carry); nothing is read before this;
#   2. no directory che-ical-mcp-release-X.Y.Z here (when there is one, it reads the remote tag
#      and says whether to use --resume or remove it), and no tag vX.Y.Z on the remote yet;
#   3. a fresh clone of the named repository, detached at the SHA; HEAD is the SHA and
#      `git status --porcelain` prints nothing;
#   4. the five version files at the SHA say X.Y.Z: Sources/CheICalMCP/Version.swift,
#      Sources/CheICalMCP/Info.plist (CFBundleVersion), mcpb/manifest.json,
#      plugin/.claude-plugin/plugin.json and the che-ical-mcp entry of .claude-plugin/marketplace.json;
#   5. `git -c tag.gpgSign=false tag vX.Y.Z <SHA>` (a lightweight tag, also when tag.gpgSign is
#      set, which would make it a signed annotated tag and open an editor; it stops when the
#      clone already has the tag);
#   6. `make release-signed`, then HEAD is still the SHA and the tree still clean, every file it
#      uploads exists (the build ends with exit 0 and no .mcpb when the mcpb CLI is not installed),
#      and each .sha256 file holds the `shasum -a 256` of its file;
#   7. `git push` of the tag without forcing (refused when the remote got a tag of that name
#      meanwhile);
#   8. the remote tag, read with `git ls-remote` by its exact ref names, names the SHA (for an
#      annotated tag the `^{}` line holds the commit);
#   9. `gh release create` with `--repo`, `--verify-tag` and `--notes-file` (gh creates a release
#      that has files as a draft, uploads the files, then publishes it, so an upload that is cut
#      off can leave a draft release);
#  10. the remote tag is read again and still names the SHA.
# The repository is named in the URL and in `--repo`, so a fork set as `origin` or a GH_REPO in
# the environment does not change where it reads or publishes. It unsets CDPATH and the GIT_*
# variables that name another repository, work tree, index or object store, so neither `cd` nor
# git works anywhere but in the clone. To push over SSH, use git's own
# `url.git@github.com:.pushInsteadOf https://github.com/`; the script has no URL option.
#
# When a step after the push fails, the tag is on the remote. Run the same command again with
# --resume, from the same directory: in the existing clone it checks HEAD, the clean tree, the
# version files and the upload files (with their .sha256 files) again, reads the remote tag,
# stops when a release vX.Y.Z already exists (`gh release view`): at a draft, with the command
# that deletes the draft and keeps the tag; at a published release, saying what the tag read.
# Otherwise it publishes and reads the tag again. It clones, tags, builds and pushes nothing.
# When a step after the clone and before the push fails, this run pushed nothing and says so:
# remove the clone it made and run again. When it stops before the clone, it made nothing:
# do not remove a directory it found there, which may be the clone an earlier run left for
# --resume. When the push itself fails, it may still have reached the remote: read the tag
# before you remove the clone, which --resume needs. When the push went through but the read in step 8
# did not give the SHA, find out where the tag points before --resume. When it stops, on a failure or
# on an interrupt (Ctrl-C), the script says which case it is.
#
# Nothing stops someone with write access from moving the tag between the read in step 8 and the
# publication; step 10 shows it. Tag protection for v* tags would close that gap; it is a
# repository setting and the maintainer's decision (#629).
#
# Tested by scripts/tests/release-test.sh against a local bare repository with make and gh
# replaced; it has not run against GitHub.
set -euo pipefail
# An exported CDPATH makes `cd "$DIR"` go elsewhere; these GIT_* variables point git at another
# repository, work tree, index or object store (the repository-local ones of `git rev-parse
# --local-env-vars`, except the config ones, plus GIT_NAMESPACE). The user's git configuration
# (GIT_CONFIG_GLOBAL, GIT_CONFIG_COUNT and the like) is kept.
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_IMPLICIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
    GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_GRAFT_FILE GIT_SHALLOW_FILE GIT_NO_REPLACE_OBJECTS GIT_REPLACE_REF_BASE \
    GIT_PREFIX GIT_INTERNAL_SUPER_PREFIX GIT_NAMESPACE

URL=https://github.com/PsychQuant/che-ical-mcp.git
REPO=PsychQuant/che-ical-mcp
SELF="$0"

usage() {
    echo "usage: $SELF [--resume] X.Y.Z <full SHA> <notes file>" >&2
    exit 2
}
stop() { echo "stop: $*" >&2; exit 1; }

RESUME=""
if [[ "${1:-}" == --resume ]]; then RESUME=1; shift; fi
[[ $# -eq 3 ]] || usage
V="$1" SHA="$2" NOTES="$3"
STAGE=checking

# Says what an unfinished run left behind and what to do next. It goes by the stage, not by $?,
# which is 0 here when a signal ended the script.
on_exit() {
    case "$STAGE" in
        checking)
            if [[ -n "$RESUME" ]]; then echo "This --resume run pushed nothing and published nothing." >&2
            else echo "This run pushed nothing and made no clone." >&2; fi ;;
        cloned)
            echo "This run pushed nothing. Remove $START/$DIR before running the script again; if the remote now has a tag $TAG, find out where it points first." >&2 ;;
        pushing)
            printf 'The push of %s to %s did not report success, but it may have gone through. Read the tag before you remove anything: %s\n' "$TAG" "$URL" "$(look)" >&2
            printf 'If it names %s, from %q, run: %q --resume %s %s %q\n' "$SHA" "$START" "$SELF" "$V" "$SHA" "$NOTES" >&2
            echo "If there is no such tag, remove $START/$DIR and run the script again. If it names another commit, find out where it came from first." >&2 ;;
        pushed-unread)
            echo "The push of $TAG to $URL went through, but the tag did not read back as $SHA. Find out where it points (git ls-remote $URL refs/tags/$TAG) before you run $SELF --resume." >&2 ;;
        pushed)
            printf 'The tag %s is on %s and names %s. From %q, run: %q --resume %s %s %q\n' "$TAG" "$URL" "$SHA" "$START" "$SELF" "$V" "$SHA" "$NOTES" >&2
            echo "If gh left a draft release $TAG (an upload cut off leaves one), --resume stops at it and says how to remove it." >&2 ;;
        published)
            echo "The release $TAG is published on $REPO, but its tag was not read back after that. Do not run the script again: read the tag, which should name $SHA: $(look)" >&2 ;;
        moved)
            echo "The release $TAG is published on $REPO, but its tag no longer names $SHA. Do not run the script again: find out who moved or removed the tag." >&2 ;;
    esac
}
trap on_exit EXIT
look() { echo "git ls-remote $URL refs/tags/$TAG 'refs/tags/$TAG^{}'"; }

[[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || stop "the version must be X.Y.Z (no leading v), not '$V'"
[[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || stop "the SHA must be the full 40-character commit SHA, not '$SHA'"
# Made absolute first, so a name starting with '-' is not read as an option.
case "$NOTES" in /*) ;; *) NOTES="$PWD/$NOTES" ;; esac
[[ -f "$NOTES" ]] || stop "no notes file $NOTES"
grep -q -- '[^[:space:]]' "$NOTES" || stop "the notes file $NOTES is blank"
if grep -Fq -e '<release notes>' -e '<發布說明>' -- "$NOTES"; then stop "the notes file $NOTES still holds the placeholder"; fi

TAG="v$V"
START="$PWD"
DIR="che-ical-mcp-release-$V"
FILES=(mcpb/server/CheICalMCP mcpb/server/CheICalMCP.sha256 "mcpb/che-ical-mcp-$V.mcpb" "mcpb/che-ical-mcp-$V.mcpb.sha256")

# The commit the remote tag names: the ^{} line for an annotated tag, else the tag's own line;
# only lines whose names are exactly the tag's count (ls-remote matches the end of every ref name).
tag_commit() {
    git ls-remote "$URL" "refs/tags/$TAG" "refs/tags/$TAG^{}" \
        | awk -v t="refs/tags/$TAG" '$2 == t { c = $1 } $2 == t "^{}" { p = $1 } END { print (p != "" ? p : c) }'
}

# The checks both paths run in the clone.
check_head() {
    [[ "$(git rev-parse HEAD)" == "$SHA" ]] || stop "HEAD is not $SHA"
    [[ -z "$(git status --porcelain)" ]] || stop "the clone has changes"
}
check_versions() {
    local got
    got=$(git show "$SHA:Sources/CheICalMCP/Version.swift" | sed -n 's/^ *static let current = "\(.*\)"$/\1/p')
    [[ "$got" == "$V" ]] || stop "Sources/CheICalMCP/Version.swift says '$got', not $V"
    got=$(git show "$SHA:Sources/CheICalMCP/Info.plist" | awk '/<key>CFBundleVersion<\/key>/ { getline; print; exit }' \
        | sed -E 's/.*<string>([^<]*)<\/string>.*/\1/')
    [[ "$got" == "$V" ]] || stop "Sources/CheICalMCP/Info.plist CFBundleVersion says '$got', not $V"
    local f
    for f in mcpb/manifest.json plugin/.claude-plugin/plugin.json; do
        got=$(git show "$SHA:$f" | python3 -c 'import json, sys; print(json.load(sys.stdin).get("version", ""))')
        [[ "$got" == "$V" ]] || stop "$f says '$got', not $V"
    done
    got=$(git show "$SHA:.claude-plugin/marketplace.json" | python3 -c 'import json, sys
print(next((p.get("version", "") for p in json.load(sys.stdin).get("plugins", []) if p.get("name") == "che-ical-mcp"), ""))')
    [[ "$got" == "$V" ]] || stop ".claude-plugin/marketplace.json (che-ical-mcp) says '$got', not $V"
}
# Every upload file exists, and each .sha256 file holds the hash of the file it names.
check_files() {
    local f sum
    for f in "${FILES[@]}"; do [[ -f "$f" ]] || stop "$f was not built"; done
    for f in "${FILES[@]}"; do
        [[ "$f" == *.sha256 ]] || continue
        sum=$(shasum -a 256 "${f%.sha256}" | awk '{ print $1 }')
        [[ "$(tr -d '[:space:]' < "$f")" == "$sum" ]] || stop "$f does not hold the SHA-256 of ${f%.sha256}"
    done
}
publish() {
    local got
    STAGE=pushed
    gh release create "$TAG" "${FILES[@]}" --repo "$REPO" --verify-tag --notes-file "$NOTES"
    STAGE=published
    got=$(tag_commit) || stop "after publishing, the remote tag $TAG could not be read"
    [[ "$got" == "$SHA" ]] || { STAGE=moved; stop "after publishing, the remote tag $TAG does not name $SHA (read: '$got')"; }
    STAGE=finished
    echo "released $TAG at $SHA"
}

if [[ -n "$RESUME" ]]; then
    [[ -d "$DIR" ]] || stop "no $DIR in $START: run --resume from the directory of the first run"
    cd "$DIR"
    check_head
    check_versions
    check_files
    remote=$(tag_commit)
    [[ -n "$remote" ]] || stop "the remote has no tag $TAG: the first run did not push it; remove $START/$DIR and run without --resume"
    [[ "$remote" == "$SHA" ]] || stop "the remote tag $TAG names $remote, not $SHA"
    # gh finds a draft by its tag as well (it looks among the drafts when no published release has
    # the tag). A view that fails, for no release or for an error, goes on to publish, where
    # --verify-tag still needs the tag on the remote.
    draft=$(gh release view "$TAG" --repo "$REPO" --json isDraft --jq .isDraft 2>/dev/null) || draft=""
    if [[ "$draft" == true ]]; then
        stop "a draft release $TAG exists on $REPO, which an upload that was cut off leaves behind. Look at it (gh release view $TAG --repo $REPO); when it is not a draft someone prepared by hand, delete it with gh release delete $TAG --repo $REPO --yes (without --cleanup-tag, which would delete the tag too) and run --resume again"
    elif [[ -n "$draft" ]]; then
        stop "a published release $TAG already exists on $REPO, and the remote tag $TAG names $SHA (read by this run). If an earlier run published it (gh can lose its answer after publishing), nothing is left to do: check its files and notes with gh release view $TAG --repo $REPO"
    fi
    publish
    exit 0
fi

if [[ -e "$DIR" ]]; then
    remote=$(tag_commit)
    if [[ "$remote" == "$SHA" ]]; then
        stop "$(printf '%s already exists, and the remote tag %s names %s: an earlier run pushed it. Do not remove the directory, which --resume needs; from %q, run: %q --resume %s %s %q' \
            "$START/$DIR" "$TAG" "$SHA" "$START" "$SELF" "$V" "$SHA" "$NOTES")"
    elif [[ -n "$remote" ]]; then
        stop "$START/$DIR already exists, and the remote tag $TAG names $remote, not $SHA; find out where it came from before you remove anything"
    fi
    stop "$START/$DIR already exists, and the remote has no tag $TAG: unless a run of the script is still going in it, remove it and run again"
fi
remote=$(tag_commit)
[[ -z "$remote" ]] || stop "the remote already has a tag $TAG, naming $remote; find out where it came from (run with --resume only if an earlier run of this script pushed it)"

STAGE=cloned
git clone --quiet "$URL" "$DIR"
cd "$DIR"
git checkout --quiet --detach "$SHA"
check_head
check_versions
git -c tag.gpgSign=false tag "$TAG" "$SHA"
make release-signed
check_head
check_files
STAGE=pushing
git push --quiet "$URL" "refs/tags/$TAG"
STAGE=pushed-unread
got=$(tag_commit) || got=""
[[ "$got" == "$SHA" ]] || stop "the remote tag $TAG does not name $SHA (read: '$got')"
STAGE=pushed
publish
