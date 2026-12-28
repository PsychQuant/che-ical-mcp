#!/bin/bash
# SessionStart: which che-ical-mcp server is installed, whether a newer plugin is out, and the current time.
# It installs nothing, registers nothing, writes nothing and names no download (#731). The wrapper,
# bin/che-ical-mcp-wrapper.sh, installs the server when Claude Code starts it, and says itself what it did; this hook
# does not foretell it. The two versions are read as the wrapper reads them.

BINARY="$HOME/bin/CheICalMCP"   # the only place the wrapper uses
PLUGIN_JSON="$(dirname "${BASH_SOURCE[0]}")/../.claude-plugin/plugin.json"
RELEASES="https://github.com/PsychQuant/che-ical-mcp/releases"
VERSION_RE='^([0-9]+)\.([0-9]+)\.([0-9]+)$'

# older A B → true when A and B are both x.y.z and A is the older one. The parts are compared as text without their leading
# zeros, the longer one being the greater, so no number is too large.
older() {
    local a b x y i
    [[ "$1" =~ $VERSION_RE ]] || return 1
    a=("${BASH_REMATCH[@]:1}")
    [[ "$2" =~ $VERSION_RE ]] || return 1
    b=("${BASH_REMATCH[@]:1}")
    for i in 0 1 2; do
        x="${a[$i]#"${a[$i]%%[!0]*}"}"; y="${b[$i]#"${b[$i]%%[!0]*}"}"
        [[ "$x" != "$y" ]] || continue
        if (( ${#x} != ${#y} )); then (( ${#x} < ${#y} )); else [[ "$x" < "$y" ]]; fi
        return
    done
    return 1
}

# The member "version" of the JSON object, when it is x.y.z and nothing else.
PLUGIN_VERSION=$([[ -f "$PLUGIN_JSON" ]] && perl -MJSON::PP -e 'local $/; open(my $in, "<", $ARGV[0]) or exit; my $all = eval { decode_json(<$in>) };
    exit unless ref $all eq "HASH"; my $v = $all->{version}; print $v if defined $v && !ref $v && $v =~ /\A[0-9]+\.[0-9]+\.[0-9]+\z/' "$PLUGIN_JSON" 2>/dev/null)
MACOS_IS=14.0.0   # when the version cannot be read: the server is asked, and nothing newer is looked for
OS_VERSION=$(sw_vers -productVersion 2>/dev/null) && [[ "$OS_VERSION" =~ ^([0-9]+)(\.[0-9]+)*$ ]] && MACOS_IS="${BASH_REMATCH[1]}.0.0"

# first_line SECONDS COMMAND… → the first line the command prints, when it is whole (it has its line end, or the command
# ended after it) and at most 4096 bytes long. The command is waited for until it ends, or for that time; then what is left
# of it and of its process group is ended. macOS has no `timeout`; perl keeps the time, so nothing the command does
# with signals or leaves behind can make this longer.
first_line() {
    perl -MPOSIX -e 'my ($t, $all) = (shift, ""); my $pid = open(my $out, "-|"); defined $pid or exit;
        if (!$pid) { setpgrp; exec @ARGV; POSIX::_exit(1) }
        my $done = sub { kill 9, -$pid, $pid; my ($line, $end) = $all =~ /\A([^\n]*)(\n?)/;
            syswrite STDOUT, $line if length $line <= 4096 && ($end || shift); POSIX::_exit(0) };
        $SIG{ALRM} = sub { $done->(0) }; alarm $t;
        while (sysread $out, my $part, 4096) { $all .= $part if length $all <= 4096 }
        waitpid $pid, 0; $done->(1)' "$@" </dev/null 2>/dev/null
}

HELP="If the calendar tools are missing in this session, wait a minute or two, run /mcp, select the plugin's server and choose Reconnect."
if older "$MACOS_IS" 14.0.0; then
    echo "⚠️  che-ical-mcp needs macOS 14 or later."
elif [[ ! -f "$BINARY" || ! -x "$BINARY" ]]; then
    echo "⚠️  che-ical-mcp: the server is not installed yet; the plugin installs it when Claude Code starts it. $HELP"
elif [[ ! "$(first_line 2 "$BINARY" --version)" =~ ^CheICalMCP[[:space:]]+v?([0-9]+\.[0-9]+\.[0-9]+)[[:space:]]*$ ]]; then
    echo "⚠️  che-ical-mcp: the installed server reports no version. $HELP"
elif INSTALLED="${BASH_REMATCH[1]}"; older "$INSTALLED" "$PLUGIN_VERSION"; then
    echo "⬆️  che-ical-mcp v$INSTALLED is installed; the plugin is v$PLUGIN_VERSION. $HELP"
else
    echo "✓ che-ical-mcp v$INSTALLED"
fi

# A newer plugin. Only on macOS 15 or later: no newer server runs on 14 (#727). The answer counts when it is a redirect to a
# release of this project. curl would write a key log, or do what its configuration file says, if it were not told otherwise.
if older 14.0.0 "$MACOS_IS" && [[ "$PLUGIN_VERSION" =~ $VERSION_RE ]] \
    && ANSWER=$(env -u SSLKEYLOGFILE curl -q -sI --max-time 5 -o /dev/null -w '%{http_code} %{redirect_url}' "$RELEASES/latest" 2>/dev/null </dev/null) \
    && [[ "$ANSWER" == 3* && "$ANSWER" != 304* ]]; then
    shopt -s nocasematch   # GitHub takes the names of an owner and a repository in any letters
    [[ "${ANSWER#* }" =~ ^https://github\.com(:443)?"${RELEASES#https://github.com}/tag/"v?([0-9.]+)([?#].*)?$ ]] && NEWEST="${BASH_REMATCH[2]}" || NEWEST=""
    shopt -u nocasematch
    if older "$PLUGIN_VERSION" "$NEWEST"; then
        echo "⬆️  Plugin v$NEWEST is available; this one is v$PLUGIN_VERSION. A plugin installed from a marketplace is updated with: claude plugin update che-ical-mcp@che-ical-mcp (after the @ goes the marketplace you installed it from), then restart Claude Code."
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
