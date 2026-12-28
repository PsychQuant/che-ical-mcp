#!/bin/bash
# Tests for plugin/bin/che-ical-mcp-wrapper.sh, the plugin's auto-download wrapper (#483).
#
# What the wrapper must do:
# - Decide from what the binary reports (`CheICalMCP --version`), not from the sidecar: download
#   when the binary is missing, cannot report a version, or reports one OLDER than the version
#   plugin.json pins; never replace a binary newer than the pin (--self-update, make install).
# - Find the asset without api.github.com (#703): the pinned release at its fixed address, and
#   the newest release (only after a 404 there) from the redirect of releases/latest.
# - Not start a binary older than the pin when the pinned release could not be installed here
#   (#703): exit 1 with the pin, the installed version and the cause. A pinned tag with no
#   release yet, and a pinned release whose asset reports an older version or none, still start
#   the installed binary with a warning.
# - The sidecar ~/bin/.CheICalMCP.version records what the installed binary reports, never the
#   pin it wanted. After a fallback to releases/latest it holds what latest shipped, so the
#   pinned release is fetched once it exists.
# - Not download a release again while ~/bin/.CheICalMCP.release says what it ships and the
#   installed binary is no worse: it reports a version not older than what the release's asset
#   reported, or the release's asset reported none and the installed file is that asset (same
#   cksum) or the version kept over it. A failed download writes no record and is retried on
#   the next spawn; deleting the record also makes the wrapper retry.
# - Never replace a binary with an asset that is not newer than what is installed at the moment
#   of the mv (the binary is probed again after the download).
# - Download in one spawn at a time (lock ~/bin/.CheICalMCP.lock); a lock whose pid is dead is
#   taken at once; a TERM during the download ends the wrapper promptly and not the download,
#   which installs the binary for the next spawn (#703); leftover temp files of killed runs are
#   removed.
# - Leave stdin alone (`--version` probes read /dev/null): stdin is the MCP channel.
#
# Hermetic: HOME is a temp dir (the wrapper installs to $HOME/bin), `curl` is a stub first on
# PATH that serves canned release JSON and writes a fake CheICalMCP (a shell script that answers
# `--version`), and the wrapper runs from a temp plugin root with its own plugin.json. Nothing
# touches the network, the real ~/bin or any calendar.
# The wrapper always runs under /bin/bash (its shebang interpreter, bash 3.2 on macOS), not
# whatever bash is first on PATH.
# Run: bash scripts/tests/plugin-wrapper-test.sh
# WRAPPER_UNDER_TEST=<path> runs the same cases against another copy (e.g. an older one).
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
WRAPPER="${WRAPPER_UNDER_TEST:-$PROJECT_DIR/plugin/bin/che-ical-mcp-wrapper.sh}"
[ -f "$WRAPPER" ] || { echo "wrapper not found: $WRAPPER"; exit 2; }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/plugin-wrapper-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
PASS=0
FAIL=0
ok()  { echo "✓ $1"; PASS=$((PASS+1)); }
bad() { echo "✗ $1"; FAIL=$((FAIL+1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
has()   { if grep -qF -- "$3" "$2"; then ok "$1"; else bad "$1 (no '$3' in $(basename "$2"))"; fi; }
hasnt() { if grep -qF -- "$3" "$2"; then bad "$1 ('$3' found in $(basename "$2"))"; else ok "$1"; fi; }
count() { grep -cF -- "$2" "$1" 2>/dev/null | tr -d ' '; }

REPO_PATH="PsychQuant/che-ical-mcp"
mkdir -p "$TMP/stub"
printf '#!/bin/sh\necho "${MACOS-27.4}"\n[ -z "${MACOS_FAILS:-}" ]\n' > "$TMP/stub/sw_vers"
chmod +x "$TMP/stub/sw_vers"

# mkfake <path> <--version output> — a CheICalMCP stand-in. `--version` prints the given line
# and swallows a line of stdin if one is there (a probe that does not read /dev/null eats the
# MCP request); anything else prints `RAN <output> <first stdin line>`, which is where the
# wrapper's final exec lands. Shared by the tests and the curl stub.
cat > "$TMP/stub/mkfake" <<'EOF'
#!/bin/bash
cat > "$1" <<FAKE
#!/bin/bash
if [ "\${1:-}" = --version ]; then read -r -t 1 _ 2>/dev/null; echo "$2"; exit 0; fi
read -r line
echo "RAN $2 \$line"
FAKE
/bin/chmod u+x "$1"
EOF
/bin/chmod u+x "$TMP/stub/mkfake"
fake_binary() { "$TMP/stub/mkfake" "$1" "CheICalMCP $2"; }

# The curl stub. A release exists when $RELEASES/tag-<tag>.json exists, or when latest.json
# names that tag (the files keep the shape of the API's release body; the wrapper never asks the
# API, and any api.github.com URL is logged as UNEXPECTED, #703). releases/latest answers the
# redirect to the tag latest.json names. A releases/download/<tag>/CheICalMCP URL of a release
# that exists writes, with -o, a fake binary whose --version prints `CheICalMCP <tag version>`,
# or the content of $RELEASES/asset-<tag>.version when present, and logs a SERVED line; for a
# release that does not exist it answers 404. $RELEASES/asset-<tag>.http-error makes the asset
# answer an HTTP error: with -f curl writes nothing and exits 22, without -f it writes the error
# body and exits 0 (real curl behavior). $DOWNLOAD_FAIL fails every download. Every call is
# logged; any other URL fails.
cat > "$TMP/stub/curl" <<'EOF'
#!/bin/bash
url="" out="" fail_flag="" wfmt="" follow="" noconfig="" range="" hdr="" first="${1:-}"
[ "$first" = -q ] && noconfig=1
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift ;;
        -w) wfmt="$2"; shift ;;
        -r) range="$2"; shift ;;
        -D) hdr="$2"; shift ;;
        --retry) shift ;;
        --max-time) max_time="$2"; shift ;;
        http*) url="$1" ;;
        -*) case "$1" in -*f*) [ "${1#--}" = "$1" ] && fail_flag=1 ;; esac
            case "$1" in -*L*) [ "${1#--}" = "$1" ] && follow=1 ;; esac
            [ "$1" = --fail ] && fail_flag=1
            [ "$1" = --location ] && follow=1 ;;
    esac
    shift
done
# ~/.curlrc must not be read: -q has to be the first argument of every call.
[ -n "$noconfig" ] || echo "UNEXPECTED no -q first: $url" >> "$CURL_LOG"
echo "$url" >> "$CURL_LOG"
echo "${max_time:-none} $url" >> "$CURL_LOG.max-time"
# The newest release is the one latest.json names (its asset URL carries the tag).
latest_tag=""
[ -f "$RELEASES/latest.json" ] && latest_tag=$(grep -oE '/releases/download/[^/]+/CheICalMCP"' "$RELEASES/latest.json" | head -1 | cut -d/ -f4)
# code <status> [content type] [redirects] — what -w prints: the fields of the caller's own format.
code() {
    local f="$wfmt"
    case "$f" in *http_code*) ;; *) return 0 ;; esac
    f=${f//'%{http_code}'/$1}
    f=${f//'%{content_type}'/${2-application/octet-stream}}
    f=${f//'%{num_redirects}'/${3-1}}
    f=${f//'%{url_effective}'/$url}
    printf "$f"
}
case "$url" in
    https://github.com/PsychQuant/che-ical-mcp/releases/latest)
        [ -n "${LOOKUP_FAIL:-}" ] && exit 7
        # Following the redirect would lose it: %{redirect_url} is empty after -L.
        [ -n "$follow" ] && exit 0
        case "$wfmt" in *redirect_url*)
            [ -n "$latest_tag" ] && printf 'https://github.com/PsychQuant/che-ical-mcp/releases/tag/%s' "$latest_tag" ;;
        esac
        exit 0 ;;
    https://github.com/PsychQuant/che-ical-mcp/releases/download/*/CheICalMCP.sha256)
        [ -n "${NO_SHA:-}" ] && exit 22
        tag="${url%/CheICalMCP.sha256}"; tag="${tag##*/}"
        report="CheICalMCP ${tag#v}"
        [ -f "$RELEASES/asset-$tag.version" ] && report=$(cat "$RELEASES/asset-$tag.version")
        "$(dirname "$0")/mkfake" "$RELEASES/sum.$$" "$report"
        if [ -n "${BAD_SHA:-}" ]; then printf '%064d\n' 0; else shasum -a 256 "$RELEASES/sum.$$" | cut -c1-64; fi > "$out"
        rm -f "$RELEASES/sum.$$"
        exit 0 ;;
    https://cdn.example/*/CheICalMCP)
        # The host a ranged asset is served from: parts only, of the file the probe announced.
        [ -n "$range" ] || exit 22
        echo "PART $range" >> "$CURL_LOG"
        [ -n "${PART_FAIL:-}" ] && [ "${range%%-*}" != 0 ] && exit 22
        tail -c +$((${range%-*} + 1)) "$RELEASES/whole" | head -c $((${range#*-} - ${range%-*} + 1)) > "$out"
        # A part of the right size with other bytes.
        [ -n "${PART_WRONG:-}" ] && [ "${range%%-*}" = 0 ] && { tr 'a-z' 'b-za' < "$out" > "$out.s"; mv "$out.s" "$out"; }
        # A part one byte short, as a broken proxy would send it.
        [ -n "${PART_SHORT:-}" ] && [ "${range%%-*}" = 0 ] && { head -c $((${range#*-})) "$out" > "$out.s"; mv "$out.s" "$out"; }
        exit 0 ;;
    https://github.com/PsychQuant/che-ical-mcp/releases/download/*/CheICalMCP)
        if [ -n "${DOWNLOAD_FAIL:-}" ]; then code 000 "" 0; exit 7; fi
        [ -n "$out" ] || exit 2
        tag="${url%/CheICalMCP}"; tag="${tag##*/}"
        # An asset is served from another host: without -L the answer is the 302 and no file.
        if [ -z "$follow" ]; then code 302 "" 0; exit 0; fi
        # The host the asset redirects to answers 404 (not the address asked for).
        if [ -n "${CDN_404:-}" ]; then
            code 404 "" 1
            [ -n "$fail_flag" ] && exit 22
            printf 'Not Found\n' > "$out"; exit 0
        fi
        # A proxy or portal answers 200 with its own page.
        if [ -n "${PORTAL_PAGE:-}" ]; then
            printf '<html>sign in</html>\n' > "$out"; code 200 "TeXt/HTML; charset=utf-8" 0; exit 0
        fi
        if [ ! -f "$RELEASES/tag-$tag.json" ] && [ "$tag" != "$latest_tag" ]; then
            code 404 "${NOT_FOUND_TYPE-text/plain; charset=utf-8}" 0
            [ -n "$fail_flag" ] && exit 22
            printf 'Not Found\n' > "$out"; exit 0
        fi
        if [ -f "$RELEASES/asset-$tag.http-error" ]; then
            code 500
            [ -n "$fail_flag" ] && exit 22
            printf 'Server Error\n' > "$out"; exit 0
        fi
        # RANGES: a server that supports byte ranges. Without it the range is ignored (status 200).
        if [ -n "${RANGES:-}" ] && [ -n "$range" ]; then
            if [ "$range" = 0-0 ]; then
                "$(dirname "$0")/mkfake" "$RELEASES/whole" "CheICalMCP ${tag#v}"
                printf 'HTTP/2 206\r\ncontent-range: bytes 0-0/%s\r\n' "$(wc -c < "$RELEASES/whole" | tr -d ' ')" > "$hdr"
                head -c 1 "$RELEASES/whole" > "$out"
                url="https://cdn.example/$tag/CheICalMCP"; code 206; exit 0
            fi
        fi
        # The plain download after a failed part answers with a page.
        if [ -n "${FALLBACK_PAGE:-}" ] && [ -z "$range" ]; then
            printf '<html>sign in</html>\n' > "$out"; code 200 "text/html" 0; exit 0
        fi
        echo "SERVED $url" >> "$CURL_LOG"
        report="CheICalMCP ${tag#v}"
        [ -f "$RELEASES/asset-$tag.version" ] && report=$(cat "$RELEASES/asset-$tag.version")
        if [ -n "${SLOW_ASSET:-}" ]; then
            # Two stages, like a real slow download: half the file, a pause, the rest.
            "$(dirname "$0")/mkfake" "$RELEASES/full.$$" "$report"
            size=$(wc -c < "$RELEASES/full.$$" | tr -d ' ')
            head -c $((size / 2)) "$RELEASES/full.$$" > "$out"
            sleep "$SLOW_ASSET"
            tail -c +$((size / 2 + 1)) "$RELEASES/full.$$" >> "$out"
            /bin/chmod u+x "$out"; rm -f "$RELEASES/full.$$"
            code 200
            exit 0
        fi
        "$(dirname "$0")/mkfake" "$out" "$report"
        code 200
        exit 0 ;;
    *) echo "UNEXPECTED $url" >> "$CURL_LOG"; exit 99 ;;
esac
EOF
/bin/chmod u+x "$TMP/stub/curl"

# release_json <file> <version> [no-tag] — a pretty-printed release body like the GitHub API's,
# with the binary and its .sha256 as assets.
release_json() {
    local tag_line="  \"tag_name\": \"v$2\","
    [ "${3:-}" = no-tag ] && tag_line="  \"name\": \"release\","
    cat > "$1" <<EOF
{
  "url": "https://api.github.com/repos/$REPO_PATH/releases/1",
$tag_line
  "assets": [
    {
      "name": "CheICalMCP.sha256",
      "browser_download_url": "https://github.com/$REPO_PATH/releases/download/v$2/CheICalMCP.sha256"
    },
    {
      "name": "CheICalMCP",
      "browser_download_url": "https://github.com/$REPO_PATH/releases/download/v$2/CheICalMCP"
    }
  ]
}
EOF
}

# setup <name> <pinned version> — a fresh HOME, plugin root and release set for one case.
setup() {
    C="$TMP/$1"
    mkdir -p "$C/home" "$C/releases" "$C/plugin/bin" "$C/plugin/.claude-plugin"
    cp "$WRAPPER" "$C/plugin/bin/che-ical-mcp-wrapper.sh"
    printf '{\n  "name": "che-ical-mcp",\n  "version": "%s",\n  "license": "MIT"\n}\n' "$2" \
        > "$C/plugin/.claude-plugin/plugin.json"
    BIN="$C/home/bin/CheICalMCP"
    SIDE="$C/home/bin/.CheICalMCP.version"
    : > "$C/curl.log"
}
install_existing() { mkdir -p "$C/home/bin"; fake_binary "$BIN" "$1"; [ -n "${2:-}" ] && echo "$2" > "$SIDE"; return 0; }
# run_wrapper [ENV=VALUE ...] — one spawn, with an MCP request line on stdin.
run_wrapper() {
    printf 'req\n' | env HOME="$C/home" PATH="$TMP/stub:$PATH" CURL_LOG="$C/curl.log" RELEASES="$C/releases" "$@" \
        /bin/bash "$C/plugin/bin/che-ical-mcp-wrapper.sh" mcp-arg > "$C/out" 2> "$C/err"
    RC=$?
}
# spawn_bg <tag> [ENV=VALUE ...] — one spawn in the background (output in $C/out.<tag>).
spawn_bg() {
    local tag="$1"; shift
    printf 'req\n' | env HOME="$C/home" PATH="$TMP/stub:$PATH" CURL_LOG="$C/curl.log" RELEASES="$C/releases" "$@" \
        /bin/bash "$C/plugin/bin/che-ical-mcp-wrapper.sh" mcp-arg > "$C/out.$tag" 2> "$C/err.$tag" &
}
release_record() { cat "$C/home/bin/.CheICalMCP.release" 2>/dev/null; }
# wait_download_started — until the stub has been asked for an asset (at most 5 s).
wait_download_started() {
    local i=0
    until grep -q "SERVED " "$C/curl.log" 2>/dev/null || (( i >= 50 )); do sleep 0.1; i=$((i + 1)); done
    sleep 0.2
}
# exits_within <pid> <seconds> → 0 when the process is gone within that time.
exits_within() {
    local i=0
    while kill -0 "$1" 2>/dev/null; do (( i >= $2 * 10 )) && return 1; sleep 0.1; i=$((i + 1)); done
    return 0
}
dead_pid() { /usr/bin/true & local p=$!; wait "$p"; echo "$p"; }
leftovers() { ls -A "$C/home/bin" | grep -vxE 'CheICalMCP|\.CheICalMCP\.version|\.CheICalMCP\.release' | tr '\n' ' '; }
bin_version() { "$BIN" --version </dev/null 2>/dev/null | awk '{print $NF}'; }
side() { tr -d '[:space:]' < "$SIDE" 2>/dev/null; }
downloads() { count "$C/curl.log" "SERVED "; }
calls() { wc -l < "$C/curl.log" | tr -d ' '; }

# 1. The #483 repro: pinned tag unreleased, fallback to latest.
setup fallback 1.23.0
release_json "$C/releases/latest.json" 1.22.0
run_wrapper
check "fallback: wrapper ran the installed binary, stdin intact" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"
check "fallback: binary is the latest release" "$(bin_version)" "1.22.0"
check "fallback: sidecar records the release fetched, not the pin" "$(side)" "1.22.0"
has "fallback: says the pin was not installed" "$C/err" "plugin wants v1.23.0"
check "fallback: no .tmp left behind" "$(leftovers)" ""

# 2. Same machine after the pinned release is published: the next spawn fetches it.
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
release_json "$C/releases/latest.json" 1.23.0
: > "$C/curl.log"
run_wrapper
check "after release: binary is the pinned release" "$(bin_version)" "1.23.0"
check "after release: sidecar is the pinned release" "$(side)" "1.23.0"
check "after release: wrapper ran the new binary" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
has "after release: downloaded the pinned asset" "$C/curl.log" "/releases/download/v1.23.0/CheICalMCP"

# 3. A machine left by the first #483 wrapper: sidecar says the pin, binary is older, pin released.
setup repair 1.23.0
install_existing 1.22.0 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "repair: stale binary replaced" "$(bin_version)" "1.23.0"
check "repair: sidecar matches binary" "$(side)" "1.23.0"
has "repair: reason names what the binary reports" "$C/err" "binary reports v1.22.0"
hasnt "repair: latest not consulted when the pin answers" "$C/curl.log" "releases/latest"

# 4. During the gap, latest is already installed: no download, at most two API calls.
setup gap 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/latest.json" 1.22.0
run_wrapper
check "gap: binary unchanged" "$(bin_version)" "1.22.0"
check "gap: sidecar records what is installed" "$(side)" "1.22.0"
check "gap: no binary download" "$(downloads)" "0"
check "gap: two API calls" "$(calls)" "2"
has "gap: warns the pin is unreleased" "$C/err" "v1.23.0 has no release yet"
check "gap: wrapper ran the binary" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"

# 5. Wrong sidecar during the gap: corrected without a download.
setup gap-wrong-sidecar 1.23.0
install_existing 1.22.0 1.23.0
release_json "$C/releases/latest.json" 1.22.0
run_wrapper
check "gap+wrong sidecar: sidecar corrected" "$(side)" "1.22.0"
check "gap+wrong sidecar: no binary download" "$(downloads)" "0"

# 6. Up to date: binary at the pin → no network at all.
setup current 1.23.0
install_existing 1.23.0 1.23.0
run_wrapper
check "current: curl never called" "$(calls)" "0"
check "current: wrapper ran the binary" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
check "current: exit status of the binary" "$RC" "0"

# 7. Fallback release body without tag_name: the sidecar still records what was installed,
#    and the pinned release is fetched once it exists.
setup no-tag 1.23.0
release_json "$C/releases/latest.json" 1.22.0 no-tag
run_wrapper
check "no tag: sidecar is what the binary reports" "$(side)" "1.22.0"
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
: > "$C/curl.log"
run_wrapper
check "no tag: next run fetches the pin" "$(bin_version)" "1.23.0"
check "no tag: next run records it" "$(side)" "1.23.0"

# 8. Pinned release body without tag_name.
setup pinned-no-tag 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0 no-tag
run_wrapper
check "pinned, no tag: sidecar is the pin" "$(side)" "1.23.0"
hasnt "pinned, no tag: no warning" "$C/err" "WARNING"

# spec-example: self-hosted-plugin-marketplace / a failed download does not start the older binary
# 9. Download of the pinned release fails with an older binary present (#703): the file is kept,
#    sidecar untouched, no .tmp, and the older binary is NOT started. The next spawn retries.
setup download-fails 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper DOWNLOAD_FAIL=1
check "download fails: binary kept on disk" "$(bin_version)" "1.22.0"
check "download fails: sidecar untouched" "$(side)" "1.22.0"
check "download fails: .tmp removed" "$(leftovers)" ""
check "download fails: exit 1" "$RC" "1"
check "download fails: the older binary is not started" "$(cat "$C/out")" ""
has "download fails: names the pin" "$C/err" "the plugin wants v1.23.0"
has "download fails: names the installed version" "$C/err" "reports v1.22.0"
has "download fails: names the cause" "$C/err" "the download of release v1.23.0 failed (HTTP status 000, curl exit 7)"
has "download fails: says it did not start" "$C/err" "The older binary is not started"
check "download fails: the newest release is not asked" "$(count "$C/curl.log" "/releases/latest")" "0"
run_wrapper
check "download fails, next spawn: installs the pin" "$(bin_version)" "1.23.0"
check "download fails, next spawn: runs it" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

# 10. Download fails with no binary: exit 1.
setup download-fails-fresh 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper DOWNLOAD_FAIL=1
check "download fails, fresh: exit 1" "$RC" "1"
has "download fails, fresh: error" "$C/err" "ERROR — the download of release v1.23.0 failed"

# 11. No release anywhere: keep an existing binary; without one, exit 1.
setup no-url 1.23.0
install_existing 1.22.0 1.22.0
run_wrapper
has "no url: warning" "$C/err" "no download URL found, keeping existing binary"
check "no url: sidecar untouched" "$(side)" "1.22.0"
check "no url: the pinned tag has no release, so the installed binary runs" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"
setup no-url-fresh 1.23.0
run_wrapper
check "no url, fresh: exit 1" "$RC" "1"
has "no url, fresh: error" "$C/err" "ERROR — no download URL found"

# 12. The binary cannot answer --version: treated as missing, replaced.
setup unreadable 1.23.0
mkdir -p "$C/home/bin"
printf '#!/bin/bash\nexit 3\n' > "$BIN"; /bin/chmod u+x "$BIN"
echo 1.23.0 > "$SIDE"
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "unreadable --version: replaced" "$(bin_version)" "1.23.0"

# 13. Sidecar missing, binary already at the pin: recorded with no network.
setup sidecar-missing 1.23.0
install_existing 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "sidecar missing: recorded" "$(side)" "1.23.0"
check "sidecar missing: curl never called" "$(calls)" "0"

# 14. plugin.json unreadable, binary present: no download (unchanged behavior).
setup no-pin 1.23.0
rm "$C/plugin/.claude-plugin/plugin.json"
install_existing 1.22.0 1.22.0
run_wrapper
check "no pin: curl never called" "$(calls)" "0"

# 15. MEDIUM 1: the pinned release's asset reports another version than its tag.
#     Three spawns, one download; the sidecar holds what the binary reports.
setup asset-mismatch 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "CheICalMCP 1.22.0" > "$C/releases/asset-v1.23.0.version"
run_wrapper; run_wrapper; run_wrapper
check "asset mismatch: one download over three spawns" "$(downloads)" "1"
check "asset mismatch: binary is what the release ships" "$(bin_version)" "1.22.0"
check "asset mismatch: sidecar is what the binary reports" "$(side)" "1.22.0"
has "asset mismatch: says what the release ships" "$C/err" "ships v1.22.0"
check "asset mismatch: still runs the binary" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"

# 16. Same, starting from an older installed binary.
setup asset-mismatch-upgrade 1.23.0
install_existing 1.21.0 1.21.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "CheICalMCP 1.22.0" > "$C/releases/asset-v1.23.0.version"
run_wrapper; run_wrapper; run_wrapper
check "asset mismatch from 1.21.0: one download" "$(downloads)" "1"
check "asset mismatch from 1.21.0: binary is what the release ships" "$(bin_version)" "1.22.0"

# 17. The fallback release's asset reports another version than its tag (during the gap).
setup gap-asset-mismatch 1.23.0
install_existing 1.20.0 1.20.0
release_json "$C/releases/latest.json" 1.22.0
echo "CheICalMCP 1.21.0" > "$C/releases/asset-v1.22.0.version"
run_wrapper; run_wrapper; run_wrapper
check "gap asset mismatch: one download over three spawns" "$(downloads)" "1"
check "gap asset mismatch: sidecar is what the binary reports" "$(side)" "1.21.0"

# 18. The pinned asset does not report a version at all: the existing binary is kept, and the
#     same release is not downloaded again.
setup asset-unusable 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "garbage" > "$C/releases/asset-v1.23.0.version"
run_wrapper; run_wrapper; run_wrapper
check "unusable asset: one download over three spawns" "$(downloads)" "1"
check "unusable asset: existing binary kept" "$(bin_version)" "1.22.0"
check "unusable asset: sidecar untouched" "$(side)" "1.22.0"
check "unusable asset: .tmp removed" "$(leftovers)" ""
has "unusable asset: warning" "$C/err" "does not report a version"

# 19. MEDIUM 2: a binary newer than the pin (--self-update, make install) is kept.
setup newer 1.23.0
install_existing 1.24.0 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "newer: binary kept" "$(bin_version)" "1.24.0"
check "newer: curl never called" "$(calls)" "0"
check "newer: sidecar records what is installed" "$(side)" "1.24.0"
has "newer: says it is newer than the pin" "$C/err" "newer than the plugin pin"
check "newer: one stderr line" "$(wc -l < "$C/err" | tr -d ' ')" "1"
check "newer: runs the newer binary" "$(cat "$C/out")" "RAN CheICalMCP 1.24.0 req"

# 20. Numeric comparison: 1.10.0 is newer than 1.9.0.
setup newer-numeric 1.9.0
install_existing 1.10.0 1.10.0
release_json "$C/releases/tag-v1.9.0.json" 1.9.0
run_wrapper
check "numeric: 1.10.0 kept over pin 1.9.0" "$(bin_version)" "1.10.0"
check "numeric: curl never called" "$(calls)" "0"

# 21. Older than the pin (sidecar already agreeing with the binary): replaced.
setup older 1.23.0
install_existing 1.22.5 1.22.5
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "older: replaced by the pin" "$(bin_version)" "1.23.0"
check "older: sidecar" "$(side)" "1.23.0"

# 22. Equal to the pin, sidecar disagreeing: kept, sidecar corrected, no network.
setup equal 1.23.0
install_existing 1.23.0 1.22.0
run_wrapper
check "equal: kept" "$(bin_version)" "1.23.0"
check "equal: curl never called" "$(calls)" "0"
check "equal: sidecar corrected" "$(side)" "1.23.0"

# 23. LOW: the asset URL answers an HTTP error: the error body is never installed.
setup asset-http-error 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
touch "$C/releases/asset-v1.23.0.http-error"
run_wrapper
check "http error: existing binary kept" "$(bin_version)" "1.22.0"
if grep -q "Not Found" "$BIN" 2>/dev/null; then bad "http error: error body not installed"; else ok "http error: error body not installed"; fi
has "http error: names the cause" "$C/err" "the download of release v1.23.0 failed (HTTP status 500, curl exit 22)"
check "http error: exit 1" "$RC" "1"
check "http error: the older binary is not started" "$(cat "$C/out")" ""

# 24. Round 2, MEDIUM 1: an `unusable` record does not protect a binary that no longer reports
#     a version (replaced from outside by a non-reporting executable): the wrapper downloads.
setup unusable-then-broken 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "garbage" > "$C/releases/asset-v1.23.0.version"
run_wrapper
has "unusable then broken: record says unusable" "$C/home/bin/.CheICalMCP.release" "unusable"
printf '#!/bin/bash\nexit 3\n' > "$BIN"; /bin/chmod u+x "$BIN"
rm "$C/releases/asset-v1.23.0.version"
run_wrapper
check "unusable then broken: downloaded again" "$(downloads)" "2"
check "unusable then broken: repaired" "$(bin_version)" "1.23.0"

# 25. Round 2, MEDIUM 2: two spawns download at once (slow two-stage asset): one download, the
#     new binary, no `unusable` record, no temp file or lock left, both run the new binary.
setup concurrent 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=2; sleep 0.3; spawn_bg b SLOW_ASSET=2; wait
check "concurrent: new binary" "$(bin_version)" "1.23.0"
check "concurrent: one download" "$(downloads)" "1"
check "concurrent: record" "$(release_record)" "1.23.0 1.23.0"
check "concurrent: no temp file or lock left" "$(leftovers)" ""
check "concurrent: first spawn runs the new binary" "$(cat "$C/out.a")" "RAN CheICalMCP 1.23.0 req"
check "concurrent: second spawn runs the new binary" "$(cat "$C/out.b")" "RAN CheICalMCP 1.23.0 req"

# 26. Same, on a fresh install.
setup concurrent-fresh 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=2; sleep 0.3; spawn_bg b SLOW_ASSET=2; wait
check "concurrent fresh: new binary" "$(bin_version)" "1.23.0"
check "concurrent fresh: one download" "$(downloads)" "1"
check "concurrent fresh: no temp file or lock left" "$(leftovers)" ""
check "concurrent fresh: second spawn runs the new binary" "$(cat "$C/out.b")" "RAN CheICalMCP 1.23.0 req"

# 27. The lock is held by another wrapper the whole time: after a bounded wait (20 s), the
#     older binary is not started (#703), nothing is downloaded, and the other wrapper's lock is
#     left alone.
setup lock-held 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
mkdir "$C/home/bin/.CheICalMCP.lock"
t0=$(date +%s)
run_wrapper
waited=$(( $(date +%s) - t0 ))
# Only a lower bound: on a loaded machine a single sleep can take minutes. The wait is by the
# clock, and the upper bound is the wrapper's own LOCK_WAIT_SECONDS.
[ "$waited" -ge 18 ] && ok "lock held: waited 20 s" || bad "lock held: waited 20 s (only $waited s)"
check "lock held: the wait is 20 s by the clock" "$(grep -c '^LOCK_WAIT_SECONDS=20 ' "$WRAPPER")" "1"
check "lock held: no download" "$(downloads)" "0"
check "lock held: exit 1" "$RC" "1"
check "lock held: the older binary is not started" "$(cat "$C/out")" ""
has "lock held: says why" "$C/err" "another start of the plugin is still installing it"
[ -d "$C/home/bin/.CheICalMCP.lock" ] && ok "lock held: other wrapper's lock left alone" || bad "lock held: other wrapper's lock left alone"

# 28. Lock held and no binary at all: exit 1 with a message, nothing to run.
setup lock-held-fresh 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
mkdir -p "$C/home/bin/.CheICalMCP.lock"
run_wrapper
check "lock held, fresh: exit 1" "$RC" "1"
has "lock held, fresh: error" "$C/err" "ERROR"

# 29. A lock older than ten minutes is stale: removed, and the download goes ahead.
setup lock-stale 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
mkdir "$C/home/bin/.CheICalMCP.lock"
touch -t "$(date -v-1H +%Y%m%d%H%M.%S)" "$C/home/bin/.CheICalMCP.lock"
run_wrapper
check "stale lock: downloaded" "$(bin_version)" "1.23.0"
check "stale lock: removed" "$(leftovers)" ""

# 30. LOW 1: during the gap, latest (1.22.0) is older than the installed 1.22.5: kept, two
#     spawns, nothing downloaded.
setup gap-older-latest 1.23.0
install_existing 1.22.5 1.22.5
release_json "$C/releases/latest.json" 1.22.0
run_wrapper; run_wrapper
check "older latest: binary kept" "$(bin_version)" "1.22.5"
check "older latest: no download" "$(downloads)" "0"
check "older latest: sidecar" "$(side)" "1.22.5"

# 31. LOW 1: the pinned asset reports 1.21.0, older than the installed 1.22.0: kept, recorded,
#     one stderr line, not downloaded again.
setup pinned-older-asset 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "CheICalMCP 1.21.0" > "$C/releases/asset-v1.23.0.version"
run_wrapper
check "older asset: binary kept" "$(bin_version)" "1.22.0"
check "older asset: record" "$(release_record)" "1.23.0 1.21.0"
check "older asset: one line about it" "$(grep -c "not newer than the installed" "$C/err" | tr -d ' ')" "1"
check "older asset: no temp file left" "$(leftovers)" ""
run_wrapper
check "older asset: not downloaded again" "$(downloads)" "1"
check "older asset: still kept" "$(bin_version)" "1.22.0"

# 32. LOW 2: during the gap, latest's body has no tag_name (the tag comes from the asset URL):
#     latest is already installed, two spawns, nothing downloaded.
setup gap-no-tag 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/latest.json" 1.22.0 no-tag
run_wrapper; run_wrapper
check "gap, no tag: no download" "$(downloads)" "0"
check "gap, no tag: binary kept" "$(bin_version)" "1.22.0"

# spec-example: self-hosted-plugin-marketplace / no case asks api.github.com
# 33. LOW 4: the lookup of the newest release gives up after 5 s; the asset download keeps its
#     long timeout. No case asks api.github.com (#703).
lookup_slow=$(cat "$TMP"/*/curl.log.max-time | grep "/releases/latest$" | grep -cv "^5 " | tr -d ' ')
check "the newest-release lookup uses --max-time 5" "$lookup_slow" "0"
lookups=$(cat "$TMP"/*/curl.log.max-time | grep -c "/releases/latest$" | tr -d ' ')
[ "$lookups" -gt 0 ] && ok "the newest-release lookup was made in some case" || bad "the newest-release lookup was made in some case"
check "no case asked api.github.com" "$(cat "$TMP"/*/curl.log | grep -c "api.github.com" | tr -d ' ')" "0"
asset_mt=$(cat "$TMP"/*/curl.log.max-time | grep "/releases/download/" | awk '{print $1}' | sort -u | tr '\n' ' ')
check "asset download uses --max-time 300" "$asset_mt" "300 "

# 34. Round 3, MEDIUM 1: the binary is replaced by a newer one (make install, --self-update)
#     while the asset downloads: the newer one survives the mv.
setup swapped-mid-download 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=2
wait_download_started
fake_binary "$C/newer" 1.24.0; mv "$C/newer" "$BIN"
wait
check "swapped: newer binary survives" "$(bin_version)" "1.24.0"
check "swapped: runs the newer binary" "$(cat "$C/out.a")" "RAN CheICalMCP 1.24.0 req"
has "swapped: says it kept the installed binary" "$C/err.a" "keeping the installed binary"
check "swapped: no temp file or lock left" "$(leftovers)" ""
run_wrapper
check "swapped: next spawn keeps it, no download" "$(downloads)" "1"

# 35. Round 3, MEDIUM 2/3, and #703: TERM during the asset download ends the wrapper within a few
#     seconds (not after the download); the download goes on in the background, and the next
#     spawn runs the new binary without another download.
setup term-mid-download 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=4; pid=$!
wait_download_started
wrapper_pid=$(pgrep -f "$C/plugin/bin/che-ical-mcp-wrapper.sh" | while read -r p; do [ "$p" = "$(cat "$C/home/bin/.CheICalMCP.lock/pid" 2>/dev/null)" ] || echo "$p"; done | tr '\n' ' ')
for p in $wrapper_pid; do [ "$(ps -o ppid= -p "$p" | tr -d ' ')" = "$(cat "$C/home/bin/.CheICalMCP.lock/pid")" ] || kill -TERM "$p" 2>/dev/null; done
if exits_within "$pid" 3; then ok "TERM: wrapper exits within 3 s"; else bad "TERM: wrapper exits within 3 s"; kill -KILL "$pid" 2>/dev/null; fi
check "TERM: the older binary is not started" "$(cat "$C/out.a")" ""
check "TERM: the download is still running (precondition)" "$(bin_version)" "1.22.0"
i=0; while [ -d "$C/home/bin/.CheICalMCP.lock" ] && [ "$i" -lt 300 ]; do sleep 0.2; i=$((i + 1)); done
check "TERM: the download went on and installed the pin" "$(bin_version)" "1.23.0"
check "TERM: no lock or temp file left" "$(leftovers)" ""
run_wrapper
check "TERM: next spawn runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
check "TERM: one download in all" "$(downloads)" "1"

# 36. KILL of the background download leaves a lock with a dead pid and a temp file: the next
#     spawn takes the lock at once, removes the temp file, and downloads.
setup kill-mid-download 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=20; pid=$!
wait_download_started
pkill -KILL -f "$C/plugin/bin/che-ical-mcp-wrapper.sh"; wait "$pid" 2>/dev/null
pkill -f "$C/home/bin/CheICalMCP" 2>/dev/null; sleep 0.2
[ -d "$C/home/bin/.CheICalMCP.lock" ] && ok "KILL: lock left behind (precondition)" || bad "KILL: lock left behind (precondition)"
run_wrapper
hasnt "KILL: next spawn did not report a held lock" "$C/err" "another start"
has "KILL: next spawn took the stale lock" "$C/err" "removing a stale download lock"
check "KILL: next spawn downloaded" "$(bin_version)" "1.23.0"
check "KILL: no lock or temp file left" "$(leftovers)" ""

# spec-example: self-hosted-plugin-marketplace / a slow download outlives the wrapper
# 36b. #703: a download slower than the wrapper's wait: the wrapper gives up after 20 s without
#      starting the older binary, the download goes on, and the next spawn runs the pin.
setup slow-download 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper SLOW_ASSET=30
check "slow download: exit 1" "$RC" "1"
check "slow download: the older binary is not started" "$(cat "$C/out")" ""
has "slow download: says it goes on" "$C/err" "goes on in the background"
i=0; while [ -d "$C/home/bin/.CheICalMCP.lock" ] && [ "$i" -lt 600 ]; do sleep 0.2; i=$((i + 1)); done
run_wrapper
check "slow download: next spawn runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
check "slow download: one download in all" "$(downloads)" "1"

# 37. A lock whose pid file names a dead process is taken at once.
setup lock-dead-pid 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
mkdir "$C/home/bin/.CheICalMCP.lock"; dead_pid > "$C/home/bin/.CheICalMCP.lock/pid"
start=$(date +%s)
run_wrapper
check "dead pid: did not wait" "$(( $(date +%s) - start < 3 ))" "1"
check "dead pid: downloaded" "$(bin_version)" "1.23.0"
check "dead pid: lock removed" "$(leftovers)" ""

# 38. Leftover temp files of killed runs are removed while the lock is held.
setup leftover-temp 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo partial > "$C/home/bin/CheICalMCP.download.Ab12Cd"
echo keep > "$C/home/bin/CheICalMCP.backup"
run_wrapper
check "leftover temp: removed, other files kept" "$(leftovers)" "CheICalMCP.backup "
check "leftover temp: downloaded" "$(bin_version)" "1.23.0"

# 39. The lock is released only when its pid file still holds the wrapper's own pid.
setup lock-foreign-pid 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=2
wait_download_started
echo $$ > "$C/home/bin/.CheICalMCP.lock/pid"
wait
check "foreign pid: download finished" "$(bin_version)" "1.23.0"
check "foreign pid: lock left alone" "$(cat "$C/home/bin/.CheICalMCP.lock/pid" 2>/dev/null)" "$$"
check "foreign pid: temp file removed" "$(leftovers)" ".CheICalMCP.lock "

# 40. LOW: fresh install whose pinned asset reports no version: installed once, and not
#     downloaded again while the installed file is that asset; a different file is replaced.
setup fresh-unusable 1.23.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
echo "garbage" > "$C/releases/asset-v1.23.0.version"
run_wrapper; run_wrapper; run_wrapper
check "fresh unusable: one download over three spawns" "$(downloads)" "1"
has "fresh unusable: says the asset reports no version" "$C/err" "does not report a version"
printf '#!/bin/bash\nexit 3\n' > "$BIN"; /bin/chmod u+x "$BIN"
run_wrapper
check "fresh unusable: a different file is downloaded over" "$(downloads)" "2"

# 41. LOW: the mv over the installed binary fails (here it is immutable): the installed
#     binary is kept, the temp file is removed, no record is written, and nothing says installed.
setup mv-fails 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
/usr/bin/chflags uchg "$BIN"
run_wrapper
/usr/bin/chflags nouchg "$BIN"
check "mv fails: installed binary kept" "$(bin_version)" "1.22.0"
check "mv fails: sidecar still the installed version" "$(side)" "1.22.0"
check "mv fails: no release record" "$(release_record)" ""
check "mv fails: nothing left behind" "$(leftovers)" ""
has "mv fails: says it could not replace the binary" "$C/err" "could not replace"
hasnt "mv fails: does not say installed" "$C/err" "installed v1.23.0"
check "mv fails: exit 1" "$RC" "1"
check "mv fails: the older binary is not started" "$(cat "$C/out")" ""
has "mv fails: the refusal names the cause" "$C/err" "could not be replaced with release v1.23.0"

# spec-example: self-hosted-plugin-marketplace / an unreleased pin still starts the installed binary
# 42. #703: the pinned tag has no release and the newest release cannot be looked up: the
#     installed binary runs (nobody can install the pin yet), with a warning.
setup unreleased-lookup-fails 1.23.0
install_existing 1.22.0 1.22.0
run_wrapper LOOKUP_FAIL=1
check "unreleased, lookup fails: runs the installed binary" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"
has "unreleased, lookup fails: warning" "$C/err" "no download URL found, keeping existing binary"
hasnt "unreleased, lookup fails: no refusal" "$C/err" "is not started"
run_wrapper LOOKUP_FAIL=1 NOT_FOUND_TYPE=
check "unreleased, 404 without a content type: runs the installed binary" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"

# 42b. #703: a server that supports ranges: eight parts at once, assembled and checked.
setup parts 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1
check "parts: runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
check "parts: eight parts" "$(count "$C/curl.log" "PART ")" "8"
check "parts: the checksum is asked for once" "$(count "$C/curl.log" "CheICalMCP.sha256")" "1"
check "parts: no whole download" "$(downloads)" "0"
check "parts: served from the host the asset redirects to" "$(count "$C/curl.log" "https://cdn.example/v1.23.0/CheICalMCP")" "8"
check "parts: the file is the asset" "$(cksum < "$BIN")" "$(cksum < "$C/releases/whole")"
check "parts: nothing left behind" "$(leftovers)" ""

# 42c. A part fails: one plain download instead.
setup parts-fail 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 PART_FAIL=1
check "part fails: runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"
check "part fails: one whole download" "$(downloads)" "1"
check "part fails: nothing left behind" "$(leftovers)" ""

setup parts-short 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 PART_SHORT=1
check "short part: one whole download" "$(downloads)" "1"
check "short part: runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

setup parts-wrong 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 PART_WRONG=1
check "wrong part: one whole download" "$(downloads)" "1"
check "wrong part: runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

# 42c2. The plain download after a failed part is a page, or does not match the checksum:
#       nothing is installed or recorded, and the older binary is not started.
setup parts-fallback-page 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 PART_FAIL=1 FALLBACK_PAGE=1
check "fallback page: exit 1" "$RC" "1"
check "fallback page: no release record" "$(release_record)" ""
has "fallback page: names the cause" "$C/err" "content type text/html"
setup parts-fallback-bad-sha 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 PART_FAIL=1 BAD_SHA=1
check "fallback checksum: exit 1" "$RC" "1"
check "fallback checksum: binary untouched" "$(bin_version)" "1.22.0"
setup plain-bad-sha 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper BAD_SHA=1
check "plain checksum: exit 1" "$RC" "1"
check "plain checksum: binary untouched" "$(bin_version)" "1.22.0"
check "plain checksum: no release record" "$(release_record)" ""

# 42d. The assembled file does not match the published checksum: not installed, not started.
setup parts-bad-sha 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 BAD_SHA=1
check "bad checksum: exit 1" "$RC" "1"
check "bad checksum: binary untouched" "$(bin_version)" "1.22.0"
has "bad checksum: names the cause" "$C/err" "does not match its published checksum"
check "bad checksum: nothing left behind" "$(leftovers)" ""

# 42e. The published checksum cannot be read: not installed, not started.
setup parts-no-sha 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper RANGES=1 NO_SHA=1
check "no checksum: exit 1" "$RC" "1"
check "no checksum: binary untouched" "$(bin_version)" "1.22.0"
has "no checksum: names the cause" "$C/err" "its published checksum could not be read"

# 42e2. The install directory cannot be written to: said at once, and the older binary not started.
setup not-writable 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
/bin/chmod u-w "$C/home/bin"
run_wrapper
/bin/chmod u+w "$C/home/bin"
check "not writable: exit 1" "$RC" "1"
has "not writable: names the cause" "$C/err" "cannot be written to"

# 42f. #703: the pinned tag has no release and the newest one takes longer than the wait: the
#      installed binary runs.
setup unreleased-slow-latest 1.23.0
install_existing 1.21.0 1.21.0
release_json "$C/releases/latest.json" 1.22.0
run_wrapper SLOW_ASSET=30
check "unreleased, slow latest: runs the installed binary" "$(cat "$C/out")" "RAN CheICalMCP 1.21.0 req"
i=0; while [ -d "$C/home/bin/.CheICalMCP.lock" ] && [ "$i" -lt 600 ]; do sleep 0.2; i=$((i + 1)); done
check "unreleased, slow latest: installed for the next start" "$(bin_version)" "1.22.0"

# 42g. #703: a download that has been running for long is not stale while its process lives.
setup long-download 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
spawn_bg a SLOW_ASSET=8
wait_download_started
touch -t 202001010000 "$C/home/bin/.CheICalMCP.lock"
run_wrapper SLOW_ASSET=8
wait
check "long download: one download" "$(downloads)" "1"
check "long download: the second start runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

# 43. #703: an upgrade to a pinned release that exists asks for the pinned asset and its
#     checksum, and not for the newest release.
setup pinned-direct 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper
check "pinned direct: the pinned asset and its checksum, nothing else" "$(grep -v "^SERVED " "$C/curl.log" | tr '\n' ' ')" "https://github.com/$REPO_PATH/releases/download/v1.23.0/CheICalMCP https://github.com/$REPO_PATH/releases/download/v1.23.0/CheICalMCP.sha256 "
check "pinned direct: runs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

# 44. #703: the refusal is about an OLDER binary only. A binary that reports no version, with a
#     failed download, is handled as before (kept and run).
setup unreadable-download-fails 1.23.0
mkdir -p "$C/home/bin"; "$TMP/stub/mkfake" "$BIN" "garbage"
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper DOWNLOAD_FAIL=1
hasnt "unreadable, download fails: no refusal" "$C/err" "is not started"
check "unreadable, download fails: exit 0" "$RC" "0"
check "unreadable, download fails: the installed binary runs" "$(cat "$C/out")" "RAN garbage req"

# 45. #703: a 404 from the host the pinned asset redirects to is not "no release yet": the
#     pinned release exists, so the older binary is not started.
setup cdn-404 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper CDN_404=1
check "cdn 404: exit 1" "$RC" "1"
check "cdn 404: the older binary is not started" "$(cat "$C/out")" ""
has "cdn 404: names the cause" "$C/err" "the download of release v1.23.0 failed (HTTP status 404, curl exit 22)"
check "cdn 404: the newest release is not asked" "$(count "$C/curl.log" "/releases/latest")" "0"

# 46. #703: a page with status 200 and a text content type is not an asset: nothing is
#     installed or recorded, and the older binary is not started.
setup portal-page 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper PORTAL_PAGE=1
check "portal page: exit 1" "$RC" "1"
check "portal page: the older binary is not started" "$(cat "$C/out")" ""
check "portal page: installed binary kept on disk" "$(bin_version)" "1.22.0"
check "portal page: no release record" "$(release_record)" ""
check "portal page: nothing left behind" "$(leftovers)" ""
has "portal page: names the cause" "$C/err" "content type TeXt/HTML"

# 47. #703: a wrapper that waited for another one's lock decides again once the lock is gone.
#     Here the pinned tag has no release: the waiter learns that itself and runs the binary.
setup lock-released-unreleased 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/latest.json" 1.22.0
mkdir "$C/home/bin/.CheICalMCP.lock"
( sleep 2; rmdir "$C/home/bin/.CheICalMCP.lock" ) &
run_wrapper
wait
check "lock released, unreleased pin: runs the installed binary" "$(cat "$C/out")" "RAN CheICalMCP 1.22.0 req"
hasnt "lock released, unreleased pin: no refusal" "$C/err" "is not started"

# 47b. #703: the lock changes hands while this wrapper waits (another waiter takes it first):
#     it keeps waiting and takes it when that one is done too.
setup lock-changes-hands 1.23.0
install_existing 1.22.0 1.22.0
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
mkdir "$C/home/bin/.CheICalMCP.lock"
( sleep 1; rmdir "$C/home/bin/.CheICalMCP.lock"; mkdir "$C/home/bin/.CheICalMCP.lock"; sleep 2; rmdir "$C/home/bin/.CheICalMCP.lock" ) &
run_wrapper
wait
check "lock changes hands: installs the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.23.0 req"

# 48. #703: the pinned release ships an older version (recorded), and the installed binary was
#     since replaced by a still older one while the download fails: started, as the record says
#     the pinned release cannot bring the pin.
setup shipped-older-then-swapped 1.23.0
install_existing 1.21.0 1.21.0
echo "1.23.0 1.22.0" > "$C/home/bin/.CheICalMCP.release"
release_json "$C/releases/tag-v1.23.0.json" 1.23.0
run_wrapper DOWNLOAD_FAIL=1
check "shipped older, swapped: the download was tried" "$(count "$C/curl.log" "/releases/download/v1.23.0/")" "1"
check "shipped older, swapped: runs the installed binary" "$(cat "$C/out")" "RAN CheICalMCP 1.21.0 req"
hasnt "shipped older, swapped: no refusal" "$C/err" "is not started"

# 49. #727: v1.25.0 is the last version for macOS 14.
setup macos-14 1.26.0
release_json "$C/releases/tag-v1.25.0.json" 1.25.0
release_json "$C/releases/tag-v1.26.0.json" 1.26.0
run_wrapper MACOS=14.8.1
check "macOS 14: installs the last version for it" "$(cat "$C/out")" "RAN CheICalMCP 1.25.0 req"
has "macOS 14: says why" "$C/err" "v1.25.0 is the last version for it, the plugin wants v1.26.0"
run_wrapper MACOS=14.8.1
check "macOS 14: downloads once" "$(downloads)" "1"
setup macos-13 1.26.0
run_wrapper MACOS=13.7
check "macOS 13: refused" "$RC" "1"
has "macOS 13: says why" "$C/err" "needs macOS 14 or later"
check "macOS 13: downloads nothing" "$(calls)" "0"
setup macos-14-unusable 1.26.0
mkdir -p "$C/home/bin"; "$TMP/stub/mkfake" "$BIN" "dyld: cannot run"
release_json "$C/releases/tag-v1.25.0.json" 1.25.0
run_wrapper MACOS=14.8.1
check "macOS 14, a binary that cannot run: replaced" "$(cat "$C/out")" "RAN CheICalMCP 1.25.0 req"
setup macos-14-older-pin 1.24.0
release_json "$C/releases/tag-v1.24.0.json" 1.24.0
run_wrapper MACOS=14.8.1
check "macOS 14, an older pin: the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.24.0 req"
setup macos-14-unusable-offline 1.26.0
mkdir -p "$C/home/bin"; "$TMP/stub/mkfake" "$BIN" "dyld: cannot run"
release_json "$C/releases/tag-v1.25.0.json" 1.25.0
run_wrapper MACOS=14.8.1 DOWNLOAD_FAIL=1
check "macOS 14, a binary that cannot run and no network: not started" "$(cat "$C/out")" ""
check "macOS 14, a binary that cannot run and no network: exit 1" "$RC" "1"
has "macOS 14, a binary that cannot run and no network: says why" "$C/err" "cannot run on macOS 14"
for macos in 15.0 27.4 ""; do
    setup "macos-new-$macos" 1.26.0
    release_json "$C/releases/tag-v1.26.0.json" 1.26.0
    run_wrapper MACOS="$macos"
    check "macOS '$macos': the pin" "$(cat "$C/out")" "RAN CheICalMCP 1.26.0 req"
done

# 50. #731: the SessionStart hook says what is installed and whether a newer plugin is out. It installs nothing, registers
# nothing, writes nothing and shows no download address; the only request asks where releases/latest leads.
mkdir -p "$TMP/hookstub" "$TMP/hookplugin/hooks" "$TMP/hookplugin/.claude-plugin" "$TMP/hooktmp"
cp "$PROJECT_DIR/plugin/hooks/check-mcp.sh" "$TMP/hookplugin/hooks/"
cat > "$TMP/hookstub/curl" <<'STUB'
#!/bin/sh
{ echo "curl, $# arguments${SSLKEYLOGFILE:+ with a key log}"; printf '[%s]\n' "$@"; } >> "$HOOK_LOG"
printf '%s' "${NEWEST#failed:}"
case "$NEWEST" in failed:*) exit 28 ;; esac
STUB
printf '#!/bin/sh\necho "claude $*" >> "$HOOK_LOG"\n' > "$TMP/hookstub/claude"
printf '#!/bin/sh\nTZ=Asia/Taipei exec /bin/date -j -f %%Y-%%m-%%dT%%H:%%M:%%S 2026-12-28T17:08:45 "$@"\n' > "$TMP/hookstub/date"
chmod +x "$TMP/hookstub/curl"
chmod +x "$TMP/hookstub/claude"
chmod +x "$TMP/hookstub/date"
RELEASES_PAGE=https://github.com/PsychQuant/che-ical-mcp/releases
LOOKUP="curl, 9 arguments
$(printf '[%s]\n' -q -sI --max-time 5 -o /dev/null -w '%{http_code} %{redirect_url}' "$RELEASES_PAGE/latest")"
hook_home() { (cd "$1" && find . -exec /usr/bin/stat -f '%N %Sp %z %Fm %Fc' {} + && find . -type f -exec cksum {} +); }   # names, modes, sizes, times of the last change (also of a mode or a date), contents
# run_hook <case> <macOS> <plugin version, the whole plugin.json, or "empty"> <what the lookup answers> <log, whole> <expected lines before the time> [what the binary prints]
run_hook() {
    C="$TMP/hook-$1"; mkdir -p "$C/home/bin"; : > "$C/log"
    [ -z "${7:-}" ] || "$TMP/stub/mkfake" "$C/home/bin/CheICalMCP" "$7"
    [ -n "${PLUGIN_JSON_KEPT:-}" ] || case "$3" in empty) : ;; '{'* | '<'*) echo "$3" ;; *) printf '{\n\t"name": "che-ical-mcp",\n\t"version": "%s"\n}\n' "$3" ;; esac > "$TMP/hookplugin/.claude-plugin/plugin.json"
    { hook_home "$C/home"; hook_home "$TMP/hookplugin"; } > "$C/before"
    env MACOS_FAILS="${MACOS_FAILS:-}" HOME="$C/home" TMPDIR="$TMP/hooktmp" LANG=en_US.UTF-8 HOOK_LOG="$C/log" MACOS="$2" NEWEST="$4" SSLKEYLOGFILE="$C/home/keys" \
        PATH="$TMP/hookstub:$TMP/stub:$PATH" /bin/bash "$TMP/hookplugin/hooks/check-mcp.sh" > "$C/out" 2> "$C/err"
    check "session check, $1: exit 0" "$?" "0"
    check "session check, $1: its output, whole" "$(cat "$C/out"; echo end)" "$6
🕐 Now: 2026-12-28T17:08:45+0800 Monday (週一)
end"
    check "session check, $1: nothing on stderr" "$(cat "$C/err"; echo end)" "end"
    { hook_home "$C/home"; hook_home "$TMP/hookplugin"; } > "$C/after"
    check "session check, $1: writes nothing" "$(diff "$C/before" "$C/after"; find "$TMP/hooktmp" -mindepth 1 -exec echo left \;)" ""
    check "session check, $1: its requests and calls, whole" "$(cat "$C/log"; echo end)" "${5:+$5
}end"
}
# own_server <case> <script> — the installed server of that case, when it must do more than print a line. $AFTER is a file
# it writes when it was left alone; its process group is that of the number in pid-<case>.
own_server() {
    mkdir -p "$TMP/hook-$1/home/bin"
    printf '#!/bin/sh\nAFTER="%s"\necho $$ > "%s"\n%s\n' "$TMP/after-$1" "$TMP/pid-$1" "$2" > "$TMP/hook-$1/home/bin/CheICalMCP"
    chmod +x "$TMP/hook-$1/home/bin/CheICalMCP"
}
now() { perl -MTime::HiRes=time -e 'print time'; }
# spec-example: self-hosted-plugin-marketplace / what the session check prints
HELP="If the calendar tools are missing in this session, wait a minute or two, run /mcp, select the plugin's server and choose Reconnect."
MISSING="⚠️  che-ical-mcp: the server is not installed yet; the plugin installs it when Claude Code starts it. $HELP"
NOVERSION="⚠️  che-ical-mcp: the installed server reports no version. $HELP"
NEWER="⬆️  Plugin v1.27.0 is available; this one is v1.26.0. A plugin installed from a marketplace is updated with: claude plugin update che-ical-mcp@che-ical-mcp (after the @ goes the marketplace you installed it from), then restart Claude Code."
SAME="302 $RELEASES_PAGE/tag/v1.26.0"
NEXT="302 $RELEASES_PAGE/tag/v1.27.0"
CURRENT="✓ che-ical-mcp v1.26.0"
run_hook current 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook with-a-v 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT" "CheICalMCP v1.26.0"
run_hook binary-ahead 15.1 1.9.0 "302 $RELEASES_PAGE/tag/v1.9.0" "$LOOKUP" "✓ che-ical-mcp v1.10.0" "CheICalMCP 1.10.0"
run_hook binary-older 15.1 1.26.0 "$SAME" "$LOOKUP" "⬆️  che-ical-mcp v1.9.0 is installed; the plugin is v1.26.0. $HELP" "CheICalMCP 1.9.0"
run_hook missing 15.1 1.26.0 "$SAME" "$LOOKUP" "$MISSING"
mkdir -p "$TMP/hook-folder/home/bin/CheICalMCP"
run_hook folder 15.1 1.26.0 "$SAME" "$LOOKUP" "$MISSING"
run_hook no-version 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION" "expected version 1.26.0"
own_server slow '(sleep 2.6; echo CheICalMCP 1.26.0; echo > "$AFTER") &
wait'
run_hook slow 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
own_server deaf 'trap "" ALRM TERM HUP
sleep 2.6
echo CheICalMCP 1.26.0
echo > "$AFTER"'
run_hook deaf 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
own_server stays 'echo CheICalMCP 1.26.0
sleep 2.6
echo > "$AFTER"'
run_hook stays 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT"
own_server stays-without-version 'echo starting
sleep 2.6
echo > "$AFTER"'
run_hook stays-without-version 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
own_server silent 'exec sleep 9'
started=$(now)
run_hook silent 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
check "session check, silent: waited for two seconds at least, and not until it ends" "$(perl -e 'my $t = $ARGV[1] - $ARGV[0]; print $t >= 2 && $t < 9 ? "yes" : $t' "$started" "$(now)")" "yes"
own_server leaves-one 'echo CheICalMCP 1.26.0
sleep 9 </dev/null >/dev/null 2>&1 &
exit 0'
run_hook leaves-one 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT"
own_server half-a-line 'printf "CheICalMCP 1.26.0"
sleep 2.6
echo 9'
run_hook half-a-line 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
own_server no-line-end 'printf "CheICalMCP 1.26.0"'
run_hook no-line-end 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT"
own_server long-line 'printf "CheICalMCP 1.26.0%9000sx\n" ""'
run_hook long-line 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION"
own_server in-time 'echo CheICalMCP 1.26.0
exec sh -c "sleep 0.2; echo more; echo ended > \"\$1\"" sh "$AFTER"'
run_hook in-time 15.1 1.26.0 "$SAME" "$LOOKUP" "$CURRENT"
check "session check, in-time: the server ended by itself, and the hook waited for it" "$(cat "$TMP/after-in-time" 2>&1)" "ended"
check "session check: no process of any of these servers is left" \
    "$(for f in "$TMP"/pid-*; do ps -axo pgid=,pid=,command= | awk -v g="$(cat "$f")" '$1 == g'; done)" ""
check "session check: how long it waits for the server" "$(grep -c '\$(first_line 2 "\$BINARY" --version)' "$PROJECT_DIR/plugin/hooks/check-mcp.sh")" "1"
sleep 1
check "session check: a server that does not end is ended, with its children" "$(ls -d "$TMP/after-slow" "$TMP/after-deaf" "$TMP/after-stays" "$TMP/after-stays-without-version" 2>/dev/null)" ""
run_hook second-line 15.1 1.26.0 "$SAME" "$LOOKUP" "$NOVERSION" "starting
CheICalMCP 1.26.0"
run_hook plugin-older 15.1 1.26.0 "$NEXT" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook missing-and-plugin-older 15.1 1.26.0 "$NEXT" "$LOOKUP" "$MISSING
$NEWER"
run_hook lookup-failed 15.1 1.26.0 "failed:$NEXT" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook lookup-empty 15.1 1.26.0 "" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook lookup-no-redirect 15.1 1.26.0 "304 $RELEASES_PAGE/tag/v1.27.0" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook lookup-other-letters 15.1 1.26.0 "300 https://github.com/psychquant/Che-iCal-MCP/releases/tag/v1.27.0" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook lookup-with-query 15.1 1.26.0 "$NEXT?from=latest" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook lookup-with-fragment 15.1 1.26.0 "$NEXT#notes" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook lookup-with-port 15.1 1.26.0 "302 https://github.com:443/PsychQuant/che-ical-mcp/releases/tag/v1.27.0" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook lookup-longer-tag 15.1 1.26.0 "$NEXT-beta" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook another-project 15.1 1.26.0 "302 https://github.com/PsychQuant/other/releases/tag/v1.27.0" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook another-page 15.1 1.26.0 "302 $RELEASES_PAGE?next=/releases/tag/v1.27.0" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook unreadable-plugin-version 15.1 broken "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook large-numbers 15.1 1.10000000000000000000.0 "302 $RELEASES_PAGE/tag/v1.10000000000000000001.0" "$LOOKUP" "✓ che-ical-mcp v1.10000000000000000000.0
${NEWER/v1.27.0 is available; this one is v1.26.0/v1.10000000000000000001.0 is available; this one is v1.10000000000000000000.0}" "CheICalMCP 1.10000000000000000000.0"
run_hook plugin-json-spaced 15.1 '{"metadata" : {"version":"1.25.0"}, "version" : "1.26.0"}' "$SAME" "$LOOKUP" "$CURRENT" "CheICalMCP 1.26.0"
run_hook plugin-json-empty-version 15.1 '{"version":"","metadata":{"version":"1.26.0"}}' "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook plugin-json-broken 15.1 '{"version":"1.25.0"' "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook plugin-json-line-end 15.1 '{"version":"1.26.0\n"}' "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook plugin-json-zero-bytes 15.1 empty "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook plugin-json-property-list 15.1 '<?xml version="1.0"?><plist version="1.0"><dict><key>version</key><string>1.26.0</string></dict></plist>' "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
rm "$TMP/hookplugin/.claude-plugin/plugin.json"
mkfifo "$TMP/hookplugin/.claude-plugin/plugin.json"
PLUGIN_JSON_KEPT=1 run_hook plugin-json-pipe 15.1 - "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
rm "$TMP/hookplugin/.claude-plugin/plugin.json"
run_hook macos-100 100.1 1.26.0 "$NEXT" "$LOOKUP" "$CURRENT
$NEWER" "CheICalMCP 1.26.0"
run_hook unreadable-macos "" 1.26.0 "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook unreadable-macos-with-text "15.x" 1.26.0 "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
MACOS_FAILS=1 run_hook failed-macos 15.1 1.26.0 "$NEXT" "" "$CURRENT" "CheICalMCP 1.26.0"
run_hook macos-14 14.8.1 1.26.0 "$NEXT" "" "⬆️  che-ical-mcp v1.25.0 is installed; the plugin is v1.26.0. $HELP" "CheICalMCP 1.25.0"
run_hook macos-14-missing 14.8.1 1.26.0 "$NEXT" "" "$MISSING"
mkdir -p "$TMP/hook-macos-13/home/bin"
printf '#!/bin/sh\necho "server $*" >> "$HOOK_LOG"\necho CheICalMCP 1.25.0\n' > "$TMP/hook-macos-13/home/bin/CheICalMCP"
chmod +x "$TMP/hook-macos-13/home/bin/CheICalMCP"
run_hook macos-13 13.6 1.26.0 "$NEXT" "" "⚠️  che-ical-mcp needs macOS 14 or later."

hasnt "no case reached an unexpected URL" <(cat "$TMP"/*/curl.log) "UNEXPECTED"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
