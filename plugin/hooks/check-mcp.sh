#!/bin/bash
# SessionStart: which che-ical-mcp server is installed, whether a newer plugin is out, and the current time.
# It installs nothing, registers nothing, writes nothing and names no download (#731). The wrapper,
# bin/che-ical-mcp-wrapper.sh, installs the server when Claude Code starts it, and says itself what it did; this hook
# does not foretell it. The two versions are read as the wrapper reads them.

BINARY="$HOME/bin/CheICalMCP"   # the only place the wrapper uses
PLUGIN_JSON="$(dirname "${BASH_SOURCE[0]}")/../.claude-plugin/plugin.json"
RELEASES="https://github.com/PsychQuant/che-ical-mcp/releases"
VERSION_RE='^([0-9]{1,9})\.([0-9]{1,9})\.([0-9]{1,9})$'

# older A B → true when A and B are both x.y.z and A is the older one.
older() {
    local a b i
    [[ "$1" =~ $VERSION_RE ]] || return 1
    a=("${BASH_REMATCH[@]:1}")
    [[ "$2" =~ $VERSION_RE ]] || return 1
    b=("${BASH_REMATCH[@]:1}")
    for i in 0 1 2; do
        (( 10#${a[$i]} < 10#${b[$i]} )) && return 0
        (( 10#${a[$i]} > 10#${b[$i]} )) && return 1
    done
    return 1
}

PLUGIN_VERSION=$(grep -oE '"version":[[:space:]]*"[^"]+"' "$PLUGIN_JSON" 2>/dev/null | head -1 | cut -d'"' -f4)
MACOS_MAJOR=$(sw_vers -productVersion 2>/dev/null | cut -d. -f1)
[[ "$MACOS_MAJOR" =~ ^[0-9]+$ ]] || MACOS_MAJOR=""   # unknown: nothing below depends on it

HELP="If the calendar tools are missing in this session, wait a minute or two, run /mcp, select the plugin's server and choose Reconnect."
if [[ -n "$MACOS_MAJOR" ]] && (( MACOS_MAJOR < 14 )); then
    echo "⚠️  che-ical-mcp needs macOS 14 or later."
elif [[ ! -f "$BINARY" || ! -x "$BINARY" ]]; then
    echo "⚠️  che-ical-mcp: the server is not installed yet; the plugin installs it when Claude Code starts it. $HELP"
else
    # perl ends it after 2 seconds: macOS has no `timeout` of its own.
    INSTALLED=$(perl -e 'alarm shift; exec @ARGV' 2 "$BINARY" --version </dev/null 2>/dev/null | head -1)
    if [[ ! "$INSTALLED" =~ ^CheICalMCP[[:space:]]+v?([0-9]+\.[0-9]+\.[0-9]+)[[:space:]]*$ ]]; then
        echo "⚠️  che-ical-mcp: the installed server reports no version. $HELP"
    elif INSTALLED="${BASH_REMATCH[1]}"; older "$INSTALLED" "$PLUGIN_VERSION"; then
        echo "⬆️  che-ical-mcp v$INSTALLED is installed; the plugin is v$PLUGIN_VERSION. $HELP"
    else
        echo "✓ che-ical-mcp v$INSTALLED"
    fi
fi

# A newer plugin. Only on macOS 15 or later: no newer server runs on 14 (#727). A lookup that fails, takes longer than 5
# seconds or leads anywhere but to a release of this project says nothing. curl would write a key log if told to.
if [[ -n "$MACOS_MAJOR" ]] && (( MACOS_MAJOR >= 15 )) && [[ "$PLUGIN_VERSION" =~ $VERSION_RE ]] \
    && LEADS_TO=$(env -u SSLKEYLOGFILE curl -q -sI --max-time 5 -o /dev/null -w '%{redirect_url}' "$RELEASES/latest" 2>/dev/null </dev/null); then
    NEWEST="${LEADS_TO#"$RELEASES/tag/"}"
    if [[ "$NEWEST" != "$LEADS_TO" ]] && older "$PLUGIN_VERSION" "${NEWEST#v}"; then
        echo "⬆️  Plugin v${NEWEST#v} is available; this one is v$PLUGIN_VERSION. A plugin installed from a marketplace is updated with: claude plugin update che-ical-mcp@che-ical-mcp (after the @ goes the marketplace you installed it from), then restart Claude Code."
    fi
fi

# Current time context (always output for temporal awareness)
NOW_ISO=$(date '+%Y-%m-%dT%H:%M:%S%z')
NOW_WEEKDAY_NUM=$(date "+%u")
NOW_EN=$(LANG=en_US.UTF-8 date "+%A")
case "$NOW_WEEKDAY_NUM" in
    1) NOW_ZH="週一" ;; 2) NOW_ZH="週二" ;; 3) NOW_ZH="週三" ;;
    4) NOW_ZH="週四" ;; 5) NOW_ZH="週五" ;; 6) NOW_ZH="週六" ;;
    7) NOW_ZH="週日" ;; *) NOW_ZH="" ;;
esac
case "$NOW_WEEKDAY_NUM" in
    1) NOW_JA="月曜日" ;; 2) NOW_JA="火曜日" ;; 3) NOW_JA="水曜日" ;;
    4) NOW_JA="木曜日" ;; 5) NOW_JA="金曜日" ;; 6) NOW_JA="土曜日" ;;
    7) NOW_JA="日曜日" ;; *) NOW_JA="" ;;
esac
LOCALE="${LANG:-en_US.UTF-8}"
case "$LOCALE" in
    zh_TW*|zh_HK*) echo "🕐 現在: ${NOW_ISO} ${NOW_ZH} (${NOW_EN})" ;;
    zh_CN*)        echo "🕐 现在: ${NOW_ISO} ${NOW_ZH} (${NOW_EN})" ;;
    ja_JP*)        echo "🕐 現在: ${NOW_ISO} ${NOW_JA} (${NOW_EN})" ;;
    *)             echo "🕐 Now: ${NOW_ISO} ${NOW_EN} (${NOW_ZH})" ;;
esac
