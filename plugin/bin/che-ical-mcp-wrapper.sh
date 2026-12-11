#!/bin/bash
# Version-aware auto-download wrapper for CheICalMCP.
#
# Design (#483):
# - Reads the pinned version from plugin.json (the plugin's intended binary version)
# - Decides from what the installed binary reports (`CheICalMCP --version`), not from the
#   sidecar: downloads when the binary is missing, cannot report a version, or reports one
#   older than the pin; never replaces a binary newer than the pin (--self-update, make install)
# - Downloads the pinned release from its fixed address (releases/download/v<pin>/CheICalMCP).
#   HTTP 404 from that address itself means the pinned tag has no release or no asset yet: with
#   a pin, only then the newest release is looked up, from the redirect of releases/latest
#   (without a pin and without a binary, the newest release is looked up at once). Requests start
#   at github.com and follow its redirects; none goes to api.github.com (#703)
# - Starts the server only with a binary that is not older than the pin (#703). An installed
#   binary that reports an older version is not started when the pinned release could not be
#   installed here (network or HTTP error, the file could not be replaced, another wrapper still
#   installing): the wrapper ends with exit 1 and says why. It is started, with a warning, when
#   the pinned asset's address answers 404 (no release or no asset under that tag yet), or when
#   the pinned release's own asset reports an older version or none. A page with a text content
#   type is a failed download
# - One download at a time: the download section holds ~/bin/.CheICalMCP.lock (mkdir, with the
#   holder's pid inside). A lock whose pid is dead, or that is older than 10 minutes, is stale and
#   taken over at once. A spawn that finds a live lock waits for it within the same 20 s, then
#   looks at what is installed without downloading. The lock is removed only by the process whose pid
#   it holds.
# - The download runs in a background process of its own process group, which holds the lock and
#   leaves its outcome in ~/bin/.CheICalMCP.last-download. The wrapper waits up to 20 s for it.
#   A signal to the wrapper (the client giving up) ends the wrapper at once and not the download:
#   the next start finds the new binary (#703). A TERM to that process stops curl and removes
#   the temp file and the lock.
#   Temp files (~/bin/CheICalMCP.download.XXXXXX) left by a killed run are removed under the lock.
# - `curl -f`, so an HTTP error body is never installed. Right before the mv the installed binary
#   is probed again: an asset that reports no version, or one not newer than what is installed at
#   that moment, does not replace a binary that reports a version.
# - ~/bin/.CheICalMCP.version (sidecar) records what the installed binary reports
# - ~/bin/.CheICalMCP.release records the last release downloaded: `<tag> <version>` (what its
#   asset reported), `<tag> unusable <version kept>`, or `<tag> unusable - <cksum>` (an asset
#   that reports no version, installed because nothing that reports one was there). While it
#   describes what is installed (a version not older than the asset's, the version kept, or the
#   same file by cksum), that release is not downloaded again. Delete it to make the wrapper
#   retry. A failed download writes no record and is retried on the next spawn.
# - The lookup of the newest release gives up after 5 s; while the pinned release does not
#   exist, each spawn makes two requests (the pinned asset, the newest release) and downloads
#   nothing when the newest release is not newer than what is installed
# - Every `--version` probe reads /dev/null: stdin is the MCP channel
#
# Tests: bash scripts/tests/plugin-wrapper-test.sh (stubbed curl, temp HOME).

set -u

REPO="PsychQuant/che-ical-mcp"
BINARY_NAME="CheICalMCP"
INSTALL_DIR="$HOME/bin"
BINARY="$INSTALL_DIR/$BINARY_NAME"
VERSION_FILE="$INSTALL_DIR/.${BINARY_NAME}.version"
RELEASE_FILE="$INSTALL_DIR/.${BINARY_NAME}.release"
RESULT_FILE="$INSTALL_DIR/.${BINARY_NAME}.last-download"
LOCK_DIR="$INSTALL_DIR/.${BINARY_NAME}.lock"
TMP_PREFIX="${BINARY}.download."
LOCK_WAIT_SECONDS=20       # how long a spawn waits for a download, its own or another's (wall clock)
LOCK_STALE_MINUTES=10
LOOKUP_MAX_TIME=5
ASSET_MAX_TIME=300
SEGMENTS=8                 # parts of the asset downloaded at once

# Locate plugin root via wrapper's own path (more reliable than $CLAUDE_PLUGIN_ROOT
# which isn't guaranteed in MCP spawn env). Wrapper lives at PLUGIN_ROOT/bin/*.sh.
PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_JSON="$PLUGIN_ROOT/.claude-plugin/plugin.json"

VERSION_RE='^([0-9]+)\.([0-9]+)\.([0-9]+)$'

# Cleanup of what this process created: the background curl, its temp file, and the lock
# only if the lock still names this process.
SELF_PID=$$
TMP_FILE=""
CURL_PID=""
OWN_LOCK=false
cleanup() {
    if [[ -n "$CURL_PID" ]]; then
        # one pid, or one for each part of the asset
        kill $CURL_PID 2>/dev/null
        wait $CURL_PID 2>/dev/null
        CURL_PID=""
    fi
    cleanup_tmp
    release_lock
}
cleanup_tmp() { [[ -n "$TMP_FILE" ]] && rm -f "$TMP_FILE" "$TMP_FILE".* 2>/dev/null; TMP_FILE=""; }
release_lock() {
    if $OWN_LOCK && [[ "$(lock_pid)" == "$SELF_PID" ]]; then
        rm -rf "$LOCK_DIR" 2>/dev/null
    fi
    OWN_LOCK=false
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# What a binary reports for itself: `CheICalMCP X.Y.Z` on stdout → `X.Y.Z`. Empty when it
# cannot run or prints something else. `--version` reads no calendar data; stdin is
# /dev/null and stderr (where a startup line can appear) is discarded.
reported_version() {
    local out
    out=$("$1" --version </dev/null 2>/dev/null | head -1 || true)
    if [[ "$out" =~ ^${BINARY_NAME}[[:space:]]+v?([0-9]+\.[0-9]+\.[0-9]+)[[:space:]]*$ ]]; then
        echo "${BASH_REMATCH[1]}"
    fi
}

# A file's CRC and size from cksum (base macOS), as `<crc>-<size>`; empty if unreadable.
file_sum() {
    [[ -f "$1" ]] || return 0
    cksum < "$1" 2>/dev/null | awk '{print $1 "-" $2}'
}

# compare_versions A B → prints -1, 0 or 1 (numeric x.y.z; both must match VERSION_RE).
compare_versions() {
    local a b i
    [[ "$1" =~ $VERSION_RE ]] && a=("${BASH_REMATCH[@]:1}")
    [[ "$2" =~ $VERSION_RE ]] && b=("${BASH_REMATCH[@]:1}")
    for i in 0 1 2; do
        if (( 10#${a[$i]} < 10#${b[$i]} )); then echo -1; return; fi
        if (( 10#${a[$i]} > 10#${b[$i]} )); then echo 1; return; fi
    done
    echo 0
}

# not_newer A B → true when A and B are both x.y.z and A <= B.
not_newer() {
    [[ "$1" =~ $VERSION_RE ]] && [[ "$2" =~ $VERSION_RE ]] && [[ "$(compare_versions "$1" "$2")" -le 0 ]]
}

# The version of the newest release, from the redirect of releases/latest
# (.../releases/tag/vX.Y.Z); empty when it cannot be read. No API request.
latest_release_version() {
    local loc
    loc=$(curl -q -sI --max-time "$LOOKUP_MAX_TIME" -o /dev/null -w '%{redirect_url}' \
        "https://github.com/$REPO/releases/latest" 2>/dev/null </dev/null || true)
    if [[ "$loc" =~ /releases/tag/v?([0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
        echo "${BASH_REMATCH[1]}"
    fi
}

# release_offers_nothing_newer TAG → true when downloading release TAG cannot improve on what
# is installed:
# - the installed binary reports a version, and the tag is not newer than it; or TAG is the
#   recorded release and its asset reported a version not newer than it, or reported none
#   while this same version was kept;
# - the installed binary reports no version, TAG is the recorded release, its asset reported
#   none, and the installed file is that asset (same cksum).
release_offers_nothing_newer() {
    [[ -n "$1" ]] || return 1
    if [[ -z "$ACTUAL_VERSION" ]]; then
        [[ -x "$BINARY" ]] && [[ "$LAST_RELEASE_TAG" == "$1" ]] && [[ "$LAST_RELEASE_REPORTED" == unusable ]] \
            && [[ -n "$LAST_RELEASE_SUM" ]] && [[ "$LAST_RELEASE_SUM" == "$(file_sum "$BINARY")" ]]
        return
    fi
    not_newer "$1" "$ACTUAL_VERSION" && return 0
    [[ "$LAST_RELEASE_TAG" == "$1" ]] || return 1
    if [[ "$LAST_RELEASE_REPORTED" == unusable ]]; then
        [[ "$LAST_RELEASE_KEPT" == "$ACTUAL_VERSION" ]]
        return
    fi
    not_newer "$LAST_RELEASE_REPORTED" "$ACTUAL_VERSION"
}

# Read the pinned version from plugin.json (empty on any failure → no pin, latest only).
DESIRED_VERSION=""
if [[ -f "$PLUGIN_JSON" ]]; then
    DESIRED_VERSION=$(grep -oE '"version":[[:space:]]*"[^"]+"' "$PLUGIN_JSON" 2>/dev/null \
        | head -1 | cut -d'"' -f4 || true)
fi
if [[ -n "$DESIRED_VERSION" ]] && ! [[ "$DESIRED_VERSION" =~ $VERSION_RE ]]; then
    echo "$BINARY_NAME: WARNING — plugin.json version '$DESIRED_VERSION' is not x.y.z; not pinning" >&2
    DESIRED_VERSION=""
fi

# load_state: the last release downloaded and what the installed binary reports; keeps the
# sidecar equal to the latter.
load_state() {
    LAST_RELEASE_TAG="" LAST_RELEASE_REPORTED="" LAST_RELEASE_KEPT="" LAST_RELEASE_SUM=""
    [[ -f "$RELEASE_FILE" ]] && read -r LAST_RELEASE_TAG LAST_RELEASE_REPORTED LAST_RELEASE_KEPT LAST_RELEASE_SUM _ \
        < "$RELEASE_FILE" 2>/dev/null
    ACTUAL_VERSION=""
    [[ -x "$BINARY" ]] && ACTUAL_VERSION=$(reported_version "$BINARY")
    local sidecar=""
    [[ -f "$VERSION_FILE" ]] && sidecar=$(tr -d '[:space:]' < "$VERSION_FILE" 2>/dev/null || true)
    if [[ -n "$ACTUAL_VERSION" ]] && [[ "$sidecar" != "$ACTUAL_VERSION" ]]; then
        echo "$ACTUAL_VERSION" > "$VERSION_FILE" 2>/dev/null
    fi
    return 0
}

# decide: sets NEED_DOWNLOAD, REASON, and NOTE (a stderr line to print when not downloading).
decide() {
    NEED_DOWNLOAD=false REASON="" NOTE=""
    if [[ ! -x "$BINARY" ]]; then
        NEED_DOWNLOAD=true
        REASON="binary not installed"
    elif [[ -z "$DESIRED_VERSION" ]]; then
        :   # no pin: keep whatever is installed
    elif [[ -n "$ACTUAL_VERSION" ]] && not_newer "$DESIRED_VERSION" "$ACTUAL_VERSION"; then
        [[ "$ACTUAL_VERSION" != "$DESIRED_VERSION" ]] && \
            NOTE="installed binary v${ACTUAL_VERSION} is newer than the plugin pin v${DESIRED_VERSION}; keeping it"
    elif release_offers_nothing_newer "$DESIRED_VERSION"; then
        # The pinned release was downloaded before and offers nothing newer than what is installed.
        if [[ "$LAST_RELEASE_REPORTED" == unusable ]]; then
            NOTE="WARNING — plugin wants v${DESIRED_VERSION}; the asset of release v${DESIRED_VERSION} does not report a version, keeping what is installed (delete $RELEASE_FILE to retry)"
        else
            NOTE="WARNING — plugin wants v${DESIRED_VERSION}; release v${DESIRED_VERSION} ships v${LAST_RELEASE_REPORTED}, keeping v${ACTUAL_VERSION} (delete $RELEASE_FILE to retry)"
        fi
    else
        NEED_DOWNLOAD=true
        REASON="plugin wants v${DESIRED_VERSION}, binary reports v${ACTUAL_VERSION:-unknown}"
    fi
    return 0
}

# The pid in the lock's pid file (digits only; empty if none).
lock_pid() { tr -cd '0-9' < "$LOCK_DIR/pid" 2>/dev/null; }

# lock_is_stale → true when the lock's holder is gone: its pid file names a dead process, it has
# no pid file and is over a minute old (killed between mkdir and writing the pid), or it is
# older than LOCK_STALE_MINUTES.
lock_is_stale() {
    local pid
    pid=$(lock_pid)
    if [[ -n "$pid" ]]; then
        kill -0 "$pid" 2>/dev/null || return 0
    elif find "$LOCK_DIR" -maxdepth 0 -mmin +1 2>/dev/null | grep -q .; then
        return 0
    fi
    find "$LOCK_DIR" -maxdepth 0 -mmin +"$LOCK_STALE_MINUTES" 2>/dev/null | grep -q .
}

try_mkdir_lock() {
    mkdir "$LOCK_DIR" 2>/dev/null || return 1
    OWN_LOCK=true
    echo "$SELF_PID" > "$LOCK_DIR/pid"
}

# take_lock → 0 when this process now holds the download lock; 1 when a live one is there.
take_lock() {
    mkdir -p "$INSTALL_DIR" 2>/dev/null
    try_mkdir_lock && return 0
    if lock_is_stale; then
        echo "$BINARY_NAME: removing a stale download lock (holder gone)" >&2
        rm -rf "$LOCK_DIR" 2>/dev/null
        try_mkdir_lock && return 0
    fi
    return 1
}

# start_download: hands the download and the lock to a background process of its own process
# group, so that the client ending this wrapper does not end the download (an asset of 27 MB can
# take longer than the client's connection timeout). Runs under the lock.
start_download() {
    echo "$BINARY_NAME: $REASON — downloading from $REPO..." >&2
    rm -f "$RESULT_FILE" 2>/dev/null
    set -m
    download_in_background </dev/null >/dev/null 2>&1 &
    CHILD_PID=$!
    set +m
    OWN_LOCK=false          # the background process releases it
}

# The background process. Its outcome goes to $RESULT_FILE before the lock is released:
#   line 1: <its pid> <download's exit status> <PIN_UNRELEASED>
#   line 2: FAILURE, then download's messages.
download_in_background() {
    local rc
    SELF_PID=$(exec /bin/sh -c 'echo "$PPID"')
    # bash 3.2 does not run an EXIT trap set in a background function, so the clean-up is called.
    trap - EXIT
    trap '' HUP
    trap 'background_cleanup; exit 130' INT
    trap 'background_cleanup; exit 143' TERM
    echo "$SELF_PID" > "$LOCK_DIR/pid"
    OWN_LOCK=true
    download 2> "$RESULT_FILE.log"
    rc=$?
    {
        echo "$SELF_PID $rc $PIN_UNRELEASED"
        echo "$FAILURE"
        cat "$RESULT_FILE.log"
    } > "$RESULT_FILE.new" 2>/dev/null
    mv "$RESULT_FILE.new" "$RESULT_FILE" 2>/dev/null
    background_cleanup
}
background_cleanup() {
    rm -f "$RESULT_FILE.log" "$RESULT_FILE.new" 2>/dev/null
    cleanup
}

# read_result → 0 when the background download this wrapper started has ended; sets RESULT_RC,
# PIN_UNRELEASED and FAILURE, and prints its messages.
read_result() {
    local pid rc unreleased failure
    [[ -f "$RESULT_FILE" ]] || return 1
    { read -r pid rc unreleased; read -r failure; } < "$RESULT_FILE" 2>/dev/null
    [[ "$pid" == "$CHILD_PID" ]] || return 1
    RESULT_RC="$rc" FAILURE="$failure" PIN_UNRELEASED=false
    [[ "$unreleased" == true ]] && PIN_UNRELEASED=true
    tail -n +3 "$RESULT_FILE" >&2 2>/dev/null
    wait "$CHILD_PID" 2>/dev/null
    return 0
}

# download_section: until LOCK_WAIT_SECONDS have passed, take the download lock when it is free,
# decide again, and start the download; return as soon as it ends or is not needed. By the
# clock, not by a count of sleeps: on a busy machine each sleep takes longer, and the wait has
# to stay under the client's connection timeout.
download_section() {
    local deadline=$((SECONDS + LOCK_WAIT_SECONDS))
    while :; do
        if [[ -z "$CHILD_PID" ]] && take_lock; then
            # Another wrapper's download may have ended just before the lock was free.
            load_state
            decide
            if ! $NEED_DOWNLOAD; then
                release_lock
                return
            fi
            start_download
        fi
        [[ -n "$CHILD_PID" ]] && read_result && return
        (( SECONDS < deadline )) || return
        sleep 0.25
    done
}

# wait_curls: waits for the background curls in $CURL_PID (a trapped signal interrupts the wait);
# the status of the first one that failed, or 0.
wait_curls() {
    local p rc=0 one
    for p in $CURL_PID; do
        wait "$p"
        one=$?
        [[ "$rc" == 0 ]] && rc=$one
    done
    CURL_PID=""
    return "$rc"
}

# fetch_asset URL → downloads into a new temp file ($TMP_FILE). HTTP_CODE holds the status of
# the last response (000 when there was none) and CURL_RC curl's exit code. ~/.curlrc is not read.
#
# The first request asks for one byte. A server that answers 206 with the total size is then
# asked for the file in SEGMENTS parts at once: GitHub's asset host limits each connection, so
# the parts take about a third of the time of one connection. The assembled file has to have
# the total size and the checksum the release publishes next to the asset (<URL>.sha256, when it
# can be read). A part that fails leads to one plain download. A server that ignores the range
# and answers 200 has sent the whole file with the first request.
#
# NOT_PUBLISHED is true only when the address asked for answered 404 without a redirect: that is
# how GitHub answers for a tag with no release or no such asset. A response whose content type
# is text (a proxy's or a portal's page with status 200) is a failed download, not an asset.
fetch_asset() {
    local f rc ctype redirects effective total
    HTTP_CODE="" CURL_RC=none NOT_PUBLISHED=false
    for f in "${TMP_PREFIX}"?????? "${TMP_PREFIX}"??????.*; do [[ -e "$f" ]] && rm -f "$f" 2>/dev/null; done
    TMP_FILE=$(mktemp "${TMP_PREFIX}XXXXXX" 2>/dev/null) || { TMP_FILE=""; return 1; }
    curl -q -fsSL --max-time "$ASSET_MAX_TIME" -r 0-0 -D "$TMP_FILE.hdr" \
        -w '%{http_code}\n%{num_redirects}\n%{content_type}\n%{url_effective}\n' \
        "$1" -o "$TMP_FILE" > "$TMP_FILE.code" 2>/dev/null </dev/null &
    CURL_PID=$!
    wait_curls
    rc=$?
    redirects="" ctype="" effective=""
    { read -r HTTP_CODE; read -r redirects; read -r ctype; read -r effective; } < "$TMP_FILE.code" 2>/dev/null
    CURL_RC=$rc
    if [[ "$rc" == 22 ]] && [[ "$HTTP_CODE" == 404 ]] && [[ "$redirects" == 0 ]]; then
        NOT_PUBLISHED=true
    fi
    [[ "$rc" == 0 ]] || return "$rc"
    case "$ctype" in
        [Tt][Ee][Xx][Tt]/*) HTTP_CODE="${HTTP_CODE:-none}, content type ${ctype%%;*}"; return 1 ;;
    esac
    [[ "$HTTP_CODE" == 206 ]] || return 0

    total=$(grep -i '^content-range:' "$TMP_FILE.hdr" 2>/dev/null | tail -1 | sed 's|.*/||' | tr -cd '0-9')
    if [[ -n "$total" ]] && [[ -n "$effective" ]] && (( total >= SEGMENTS )) \
        && fetch_segments "$effective" "$total"; then
        checksum_matches "$1" && return 0
        HTTP_CODE="206, the file does not match its published checksum"
        return 1
    fi
    curl -q -fsSL --max-time "$ASSET_MAX_TIME" "$1" -o "$TMP_FILE" 2>/dev/null </dev/null &
    CURL_PID=$!
    wait_curls
    rc=$?
    CURL_RC=$rc
    return "$rc"
}

# fetch_segments URL TOTAL → the file in SEGMENTS parts at once, assembled in $TMP_FILE.
fetch_segments() {
    local i from to
    i=0
    while (( i < SEGMENTS )); do
        from=$(( $2 * i / SEGMENTS ))
        to=$(( $2 * (i + 1) / SEGMENTS - 1 ))
        curl -q -fsSL --max-time "$ASSET_MAX_TIME" --retry 2 -r "$from-$to" "$1" -o "$TMP_FILE.p$i" 2>/dev/null </dev/null &
        CURL_PID="$CURL_PID $!"
        i=$((i + 1))
    done
    wait_curls || return 1
    : > "$TMP_FILE"
    i=0
    while (( i < SEGMENTS )); do
        cat "$TMP_FILE.p$i" >> "$TMP_FILE" 2>/dev/null || return 1
        rm -f "$TMP_FILE.p$i" 2>/dev/null
        i=$((i + 1))
    done
    [[ "$(wc -c < "$TMP_FILE" | tr -d ' ')" == "$2" ]]
}

# checksum_matches URL → false when <URL>.sha256 gives a checksum and $TMP_FILE has another one.
checksum_matches() {
    local want
    want=$(curl -q -fsSL --max-time "$ASSET_MAX_TIME" "$1.sha256" 2>/dev/null </dev/null | head -1 | cut -c1-64)
    [[ "$want" =~ ^[0-9a-f]{64}$ ]] || return 0
    [[ "$(shasum -a 256 "$TMP_FILE" 2>/dev/null | cut -c1-64)" == "$want" ]]
}

# pinned_release_ships_older → true when the pinned release was downloaded before and its asset
# reported a version older than the pin, or none (the record names the pinned tag).
pinned_release_ships_older() {
    [[ -n "$DESIRED_VERSION" ]] && [[ "$LAST_RELEASE_TAG" == "$DESIRED_VERSION" ]] || return 1
    [[ "$LAST_RELEASE_REPORTED" == unusable ]] && return 0
    [[ "$LAST_RELEASE_REPORTED" =~ $VERSION_RE ]] \
        && [[ "$(compare_versions "$LAST_RELEASE_REPORTED" "$DESIRED_VERSION")" == -1 ]]
}

# download: fetch the release to install, probe it, and install or keep. Runs under the lock.
download() {
    # The pinned release first, from its fixed address. Only a 404 there (the tag has no release
    # or no asset yet) leads to the newest release.
    local URL="" FETCHED_VERSION="" REPORTED_VERSION INSTALLED_NOW
    if [[ -n "$DESIRED_VERSION" ]]; then
        FETCHED_VERSION="$DESIRED_VERSION"
        URL="https://github.com/$REPO/releases/download/v$DESIRED_VERSION/$BINARY_NAME"
        if ! fetch_asset "$URL"; then
            cleanup_tmp
            if $NOT_PUBLISHED; then
                PIN_UNRELEASED=true
                URL=""
            else
                FAILURE="the download of release v${DESIRED_VERSION} failed (HTTP status ${HTTP_CODE:-none}, curl exit ${CURL_RC})"
                if [[ -x "$BINARY" ]]; then
                    echo "$BINARY_NAME: WARNING — $FAILURE" >&2
                    return 0
                fi
                echo "$BINARY_NAME: ERROR — $FAILURE. Install manually: https://github.com/$REPO/releases" >&2
                return 1
            fi
        fi
    fi

    if [[ -z "$URL" ]]; then
        FETCHED_VERSION=$(latest_release_version)
        if [[ -z "$FETCHED_VERSION" ]]; then
            if [[ -x "$BINARY" ]]; then
                echo "$BINARY_NAME: WARNING — no download URL found, keeping existing binary" >&2
                return 0
            fi
            echo "$BINARY_NAME: ERROR — no download URL found at $REPO. Install manually: https://github.com/$REPO/releases" >&2
            return 1
        fi
        if [[ -x "$BINARY" ]] && release_offers_nothing_newer "$FETCHED_VERSION"; then
            # The newest release offers nothing newer than what is installed (typically: the
            # pinned tag has no release yet and latest is what we have). Nothing to download.
            echo "$BINARY_NAME: WARNING — v${DESIRED_VERSION:-latest} has no release yet; keeping installed v${ACTUAL_VERSION:-unknown} (latest is v${FETCHED_VERSION})" >&2
            return 0
        fi
        URL="https://github.com/$REPO/releases/download/v$FETCHED_VERSION/$BINARY_NAME"
        if ! fetch_asset "$URL"; then
            cleanup_tmp
            if [[ -x "$BINARY" ]]; then
                echo "$BINARY_NAME: WARNING — download failed, keeping existing binary" >&2
                return 0
            fi
            echo "$BINARY_NAME: ERROR — download failed" >&2
            return 1
        fi
    fi

    # The temp file is this process's own and curl finished writing it: the probe is final.
    chmod +x "$TMP_FILE"
    REPORTED_VERSION=$(reported_version "$TMP_FILE")
    # What is installed now: make install or --self-update may have replaced it meanwhile.
    INSTALLED_NOW=""
    [[ -x "$BINARY" ]] && INSTALLED_NOW=$(reported_version "$BINARY")
    if [[ -z "$REPORTED_VERSION" ]] && [[ -n "$INSTALLED_NOW" ]]; then
        echo "${FETCHED_VERSION:-unknown} unusable $INSTALLED_NOW" > "$RELEASE_FILE"
        cleanup_tmp
        echo "$BINARY_NAME: WARNING — the asset of release v${FETCHED_VERSION:-unknown} does not report a version; keeping the installed binary v${INSTALLED_NOW}" >&2
        return 0
    fi
    if [[ -n "$REPORTED_VERSION" ]] && [[ -n "$INSTALLED_NOW" ]] && not_newer "$REPORTED_VERSION" "$INSTALLED_NOW"; then
        echo "${FETCHED_VERSION:-unknown} $REPORTED_VERSION" > "$RELEASE_FILE"
        cleanup_tmp
        echo "$BINARY_NAME: WARNING — release v${FETCHED_VERSION:-unknown} ships v${REPORTED_VERSION}, not newer than the installed v${INSTALLED_NOW}; keeping the installed binary" >&2
        return 0
    fi
    local record
    if [[ -n "$REPORTED_VERSION" ]]; then
        record="${FETCHED_VERSION:-unknown} $REPORTED_VERSION"
    else
        record="${FETCHED_VERSION:-unknown} unusable - $(file_sum "$TMP_FILE")"
    fi
    # The record and the sidecar describe what is installed, so they are written only after
    # the mv succeeds. A failed mv (an immutable or busy target) keeps the installed binary
    # and writes no record, so the next spawn tries again and says so again.
    rm -f "$TMP_FILE".* 2>/dev/null
    if ! mv "$TMP_FILE" "$BINARY" 2>/dev/null; then
        cleanup_tmp
        FAILURE="$BINARY could not be replaced with release v${FETCHED_VERSION:-unknown}"
        echo "$BINARY_NAME: ERROR — could not replace $BINARY with release v${FETCHED_VERSION:-unknown}; keeping the installed binary" >&2
        return 0
    fi
    TMP_FILE=""
    echo "$record" > "$RELEASE_FILE"
    echo "${REPORTED_VERSION:-unknown}" > "$VERSION_FILE"
    if [[ -z "$REPORTED_VERSION" ]]; then
        echo "$BINARY_NAME: WARNING — the asset of release v${FETCHED_VERSION:-unknown} does not report a version; installed it because nothing that reports one was installed" >&2
    elif [[ -n "$DESIRED_VERSION" ]] && [[ "$FETCHED_VERSION" != "$DESIRED_VERSION" ]]; then
        echo "$BINARY_NAME: WARNING — plugin wants v${DESIRED_VERSION}, which has no release yet; installed release v${FETCHED_VERSION:-unknown}, which ships v${REPORTED_VERSION}" >&2
    elif [[ -n "$DESIRED_VERSION" ]] && [[ "$REPORTED_VERSION" != "$DESIRED_VERSION" ]]; then
        echo "$BINARY_NAME: WARNING — plugin wants v${DESIRED_VERSION}; release v${FETCHED_VERSION} ships v${REPORTED_VERSION}, installed it" >&2
    else
        echo "$BINARY_NAME: installed v${REPORTED_VERSION}" >&2
    fi
    return 0
}

PIN_UNRELEASED=false       # the pinned tag answered 404: nobody can install it yet
FAILURE=""                 # why the pinned release was not installed here
CHILD_PID=""               # the background download this wrapper started
RESULT_RC=""               # its exit status, once it has ended
load_state
decide
if $NEED_DOWNLOAD; then
    download_section
    if [[ -n "$RESULT_RC" ]]; then
        [[ "$RESULT_RC" == 0 ]] || exit 1
        NOTE=""
    else
        load_state
        decide
        if $NEED_DOWNLOAD; then
            if [[ -n "$CHILD_PID" ]]; then
                FAILURE="its download has not ended after $LOCK_WAIT_SECONDS s and goes on in the background"
            elif [[ -d "$LOCK_DIR" ]]; then
                FAILURE="another start of the plugin is still installing it"
            else
                FAILURE="the download lock $LOCK_DIR could not be created"
            fi
            if [[ ! -x "$BINARY" ]]; then
                echo "$BINARY_NAME: ERROR — no binary is installed yet: $FAILURE. Start the server again in a minute" >&2
                exit 1
            fi
            NOTE="WARNING — $FAILURE; running the installed v${ACTUAL_VERSION:-unknown} for now"
        fi
    fi
fi
# The server starts only with a binary that is not older than the pin (#703). Two cases still
# start an older one, with the warning printed above: the pinned tag has no release yet, and
# the pinned release's own asset reports an older version or none (recorded in $RELEASE_FILE).
load_state
if [[ -n "$DESIRED_VERSION" ]] && [[ "$ACTUAL_VERSION" =~ $VERSION_RE ]] \
    && [[ "$(compare_versions "$ACTUAL_VERSION" "$DESIRED_VERSION")" == -1 ]] \
    && ! $PIN_UNRELEASED && ! pinned_release_ships_older; then
    echo "$BINARY_NAME: ERROR — the plugin wants v${DESIRED_VERSION} and the installed binary reports v${ACTUAL_VERSION}: ${FAILURE:-release v${DESIRED_VERSION} was not installed}. The older binary is not started. Start the server again in a minute, or install v${DESIRED_VERSION} by hand: https://github.com/$REPO/releases/tag/v${DESIRED_VERSION}" >&2
    exit 1
fi
[[ -n "$NOTE" ]] && echo "$BINARY_NAME: $NOTE" >&2

cleanup
trap - EXIT
exec "$BINARY" "$@"
