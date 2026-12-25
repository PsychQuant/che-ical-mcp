#!/usr/bin/env bash
# Tests for plugin/bin/find-ical-config.sh (openspec change add-calendar-routing, #337).
# Run: bash plugin/bin/tests/find-ical-config.test.sh   (exit 0 = all pass)
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
HELPER="$HERE/../find-ical-config.sh"

ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
ROOT="$(cd "$ROOT" && pwd -P)"   # physical path: /var vs /private/var on macOS

HOME_DIR="$ROOT/home"
cfg() { mkdir -p "$1/.claude/.ical" && : > "$1/.claude/.ical/config.yaml"; }

# Tree:
#   home/.claude/.ical/config.yaml                 user-level
#   home/Conf/.claude/.ical/config.yaml            parent config
#   home/Conf/2026/sub                             no config of its own
#   home/Conf/2026/talk/.claude/.ical/config.yaml  closer config
#   home/outer/.claude/.ical/config.yaml           outside the repo boundary
#   home/outer/repo/.git/ + src/                   repo without config
#   home/outer/repo2/.git (file) + src/            repo with config at its root
#   home/empty/x                                   nothing above but home
#   other/.claude/.ical/config.yaml                outside $HOME
mkdir -p "$HOME_DIR" "$HOME_DIR/Conf/2026/sub" "$HOME_DIR/Conf/2026/talk" \
  "$HOME_DIR/outer/repo/.git" "$HOME_DIR/outer/repo/src" \
  "$HOME_DIR/outer/repo2/src" "$HOME_DIR/empty/x" "$ROOT/other/deep"
cfg "$HOME_DIR"
cfg "$HOME_DIR/Conf"
cfg "$HOME_DIR/Conf/2026/talk"
cfg "$HOME_DIR/outer"
cfg "$HOME_DIR/outer/repo2"
: > "$HOME_DIR/outer/repo2/.git"
cfg "$ROOT/other"
ln -s "$HOME_DIR/Conf/2026" "$HOME_DIR/link"
# A config whose .ical directory anyone can write to is not trusted (it could be swapped after the check).
mkdir -p "$HOME_DIR/wide/x"
cfg "$HOME_DIR/wide"
chmod 777 "$HOME_DIR/wide/.claude/.ical"
# ...also when the directory is reached through a symlink, when the file itself is writable by
# others, and when .claude is.
mkdir -p "$HOME_DIR/symd/.claude" "$HOME_DIR/symd/x"
ln -s "$HOME_DIR/wide/.claude/.ical" "$HOME_DIR/symd/.claude/.ical"
mkdir -p "$HOME_DIR/filew/x"
cfg "$HOME_DIR/filew"
chmod 666 "$HOME_DIR/filew/.claude/.ical/config.yaml"
mkdir -p "$HOME_DIR/clw/x"
cfg "$HOME_DIR/clw"
chmod 777 "$HOME_DIR/clw/.claude"
mkdir -p "$HOME_DIR/groupw/x"
cfg "$HOME_DIR/groupw"
chmod 775 "$HOME_DIR/groupw/.claude/.ical"

pass=0
fail=0
run() { HOME="$HOME_DIR" bash "$HELPER" "$@" 2>/dev/null; }

check() { # name expected-stdout expected-status start_dir
  local name="$1" want="$2" want_rc="$3" start="$4" got rc
  got="$(run "$start")"; rc=$?
  if [ "$got" = "$want" ] && [ "$rc" = "$want_rc" ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     want [%s] rc=%s\n     got  [%s] rc=%s\n' "$name" "$want" "$want_rc" "$got" "$rc"
  fi
}

CONF="$HOME_DIR/Conf/.claude/.ical/config.yaml"
USER_CFG="$HOME_DIR/.claude/.ical/config.yaml"

check "a parent folder's config covers a subfolder" "$CONF" 0 "$HOME_DIR/Conf/2026/sub"
check "the closest config wins, no merging" "$HOME_DIR/Conf/2026/talk/.claude/.ical/config.yaml" 0 "$HOME_DIR/Conf/2026/talk"
check "the starting directory's own config counts" "$CONF" 0 "$HOME_DIR/Conf"
check "the walk stops at a repository boundary, then the user-level config" "$USER_CFG" 0 "$HOME_DIR/outer/repo/src"
check "the repository root's own config is still found" "$HOME_DIR/outer/repo2/.claude/.ical/config.yaml" 0 "$HOME_DIR/outer/repo2/src"
check "a .git file (worktree or submodule) is a boundary too" "$HOME_DIR/outer/repo2/.claude/.ical/config.yaml" 0 "$HOME_DIR/outer/repo2"
check "the walk stops before \$HOME, then the user-level config" "$USER_CFG" 0 "$HOME_DIR/empty/x"
check "a symlinked start directory is resolved to its physical path" "$CONF" 0 "$HOME_DIR/link/sub"
check "a config in a world-writable .ical directory is ignored" "$USER_CFG" 0 "$HOME_DIR/wide/x"
check "a config in a group-writable .ical directory is ignored" "$USER_CFG" 0 "$HOME_DIR/groupw/x"
check "a .ical symlink to a world-writable directory is ignored" "$USER_CFG" 0 "$HOME_DIR/symd/x"
check "a config file writable by others is ignored" "$USER_CFG" 0 "$HOME_DIR/filew/x"
check "a world-writable .claude directory is ignored" "$USER_CFG" 0 "$HOME_DIR/clw/x"
check "a start directory outside \$HOME walks to the root" "$ROOT/other/.claude/.ical/config.yaml" 0 "$ROOT/other/deep"

# Default start directory is the current directory.
got="$(cd "$HOME_DIR/Conf/2026/sub" && HOME="$HOME_DIR" bash "$HELPER" 2>/dev/null)"; rc=$?
if [ "$got" = "$CONF" ] && [ "$rc" = 0 ]; then
  pass=$((pass + 1)); echo "ok   no argument starts from the current directory"
else
  fail=$((fail + 1)); printf 'FAIL no argument starts from the current directory\n     got [%s] rc=%s\n' "$got" "$rc"
fi

# #631 item 7: a candidate the walk sees but cannot use is reported on stderr like an untrusted one, so a
# caller that splits on "a skip warning or not" never reads a silent skip as "no config here".
wcheck() { # name expected-stdout expected-status start_dir expected-stderr-substring ("" = stderr must be empty)
  local name="$1" want="$2" want_rc="$3" start="$4" want_err="$5" got rc err
  err="$(HOME="$HOME_DIR" bash "$HELPER" "$start" 2>&1 >/dev/null)"
  got="$(run "$start")"; rc=$?
  local err_ok=1
  if [ -z "$want_err" ]; then [ -z "$err" ] || err_ok=0; else case "$err" in *"$want_err"*) ;; *) err_ok=0 ;; esac; fi
  if [ "$got" = "$want" ] && [ "$rc" = "$want_rc" ] && [ "$err_ok" = 1 ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     want [%s] rc=%s stderr~[%s]\n     got  [%s] rc=%s stderr [%s]\n' \
      "$name" "$want" "$want_rc" "$want_err" "$got" "$rc" "$err"
  fi
}
mkdir -p "$HOME_DIR/cfgdir/x" "$HOME_DIR/cfgdir/.claude/.ical/config.yaml"
wcheck "a config.yaml that is a directory is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/cfgdir/x" \
  "ignoring $HOME_DIR/cfgdir/.claude/.ical/config.yaml (not a regular file)"
mkdir -p "$HOME_DIR/dangle/x" "$HOME_DIR/dangle/.claude/.ical"
ln -s "$ROOT/nowhere.yaml" "$HOME_DIR/dangle/.claude/.ical/config.yaml"
wcheck "a config.yaml symlink whose target is missing is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/dangle/x" \
  "ignoring $HOME_DIR/dangle/.claude/.ical/config.yaml (a symlink whose target is missing or cannot be reached)"
mkdir -p "$HOME_DIR/icalfile/x" "$HOME_DIR/icalfile/.claude"
: > "$HOME_DIR/icalfile/.claude/.ical"
wcheck "a .ical that cannot be entered (a regular file) is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/icalfile/x" \
  "ignoring $HOME_DIR/icalfile/.claude/.ical/config.yaml ($HOME_DIR/icalfile/.claude/.ical cannot be entered)"
mkdir -p "$HOME_DIR/icaldangle/x" "$HOME_DIR/icaldangle/.claude"
ln -s "$ROOT/nowhere-dir" "$HOME_DIR/icaldangle/.claude/.ical"
wcheck "a .ical symlink that leads nowhere is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/icaldangle/x" \
  "ignoring $HOME_DIR/icaldangle/.claude/.ical/config.yaml ($HOME_DIR/icaldangle/.claude/.ical cannot be entered)"
if [ "$(id -u)" != 0 ]; then
  mkdir -p "$HOME_DIR/icallocked/x" "$HOME_DIR/icallocked/.claude/.ical"
  chmod 000 "$HOME_DIR/icallocked/.claude/.ical"
  wcheck "a .ical without search permission is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/icallocked/x" \
    "ignoring $HOME_DIR/icallocked/.claude/.ical/config.yaml ($HOME_DIR/icallocked/.claude/.ical cannot be entered)"
  chmod 755 "$HOME_DIR/icallocked/.claude/.ical"
  mkdir -p "$HOME_DIR/claudelocked/x" "$HOME_DIR/claudelocked/.claude/.ical"
  chmod 000 "$HOME_DIR/claudelocked/.claude"
  wcheck "a .claude without search permission is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/claudelocked/x" \
    "ignoring $HOME_DIR/claudelocked/.claude/.ical/config.yaml ($HOME_DIR/claudelocked/.claude cannot be entered)"
  chmod 755 "$HOME_DIR/claudelocked/.claude"
  # An empty .claude without search permission is reported too: the finder cannot see that it holds no .ical.
  mkdir -p "$HOME_DIR/claudeempty/x" "$HOME_DIR/claudeempty/.claude"
  chmod 000 "$HOME_DIR/claudeempty/.claude"
  wcheck "an empty .claude without search permission is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/claudeempty/x" \
    "ignoring $HOME_DIR/claudeempty/.claude/.ical/config.yaml ($HOME_DIR/claudeempty/.claude cannot be entered)"
  chmod 755 "$HOME_DIR/claudeempty/.claude"
  # The target is there, but a directory on the way to it cannot be searched, so the finder cannot tell it from a
  # missing one: the reason must not say that the link leads nowhere.
  mkdir -p "$HOME_DIR/linklocked/x" "$HOME_DIR/linklocked/.claude/.ical" "$HOME_DIR/linklocked/target"
  : > "$HOME_DIR/linklocked/target/config.yaml"
  ln -s "$HOME_DIR/linklocked/target/config.yaml" "$HOME_DIR/linklocked/.claude/.ical/config.yaml"
  chmod 000 "$HOME_DIR/linklocked/target"
  wcheck "a config.yaml symlink whose target cannot be reached is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/linklocked/x" \
    "ignoring $HOME_DIR/linklocked/.claude/.ical/config.yaml (a symlink whose target is missing or cannot be reached)"
  chmod 755 "$HOME_DIR/linklocked/target"
else
  echo "skip a .ical without search permission (running as root, which can enter it)"
  echo "skip a .claude without search permission (running as root, which can enter it)"
  echo "skip an empty .claude without search permission (running as root, which can enter it)"
  echo "skip a config.yaml symlink whose target cannot be reached (running as root, which can reach it)"
fi
mkdir -p "$HOME_DIR/claudefile/x"
: > "$HOME_DIR/claudefile/.claude"
wcheck "a .claude that cannot be entered (a regular file) is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/claudefile/x" \
  "ignoring $HOME_DIR/claudefile/.claude/.ical/config.yaml ($HOME_DIR/claudefile/.claude cannot be entered)"
mkdir -p "$HOME_DIR/claudedangle/x"
ln -s "$ROOT/nowhere-claude" "$HOME_DIR/claudedangle/.claude"
wcheck "a .claude symlink that leads nowhere is skipped with a warning" "$USER_CFG" 0 "$HOME_DIR/claudedangle/x" \
  "ignoring $HOME_DIR/claudedangle/.claude/.ical/config.yaml ($HOME_DIR/claudedangle/.claude cannot be entered)"
# The walk goes on past a candidate it cannot use (verify round 1 of PR #723, row 5): with a usable project config
# farther up, below $HOME, that config is printed. The cases above all end at the user-level config, which a finder
# that stopped the walk at the first unusable candidate would also print.
mkdir -p "$HOME_DIR/walkdir/a/b" "$HOME_DIR/walkdir/a/.claude/.ical/config.yaml"
cfg "$HOME_DIR/walkdir"
wcheck "the walk goes on past a config.yaml that is a directory to a farther project config" \
  "$HOME_DIR/walkdir/.claude/.ical/config.yaml" 0 "$HOME_DIR/walkdir/a/b" \
  "ignoring $HOME_DIR/walkdir/a/.claude/.ical/config.yaml (not a regular file)"
mkdir -p "$HOME_DIR/walkdangle/a/b" "$HOME_DIR/walkdangle/a/.claude/.ical"
ln -s "$ROOT/nowhere-walk.yaml" "$HOME_DIR/walkdangle/a/.claude/.ical/config.yaml"
cfg "$HOME_DIR/walkdangle"
wcheck "the walk goes on past a dangling config.yaml symlink to a farther project config" \
  "$HOME_DIR/walkdangle/.claude/.ical/config.yaml" 0 "$HOME_DIR/walkdangle/a/b" \
  "ignoring $HOME_DIR/walkdangle/a/.claude/.ical/config.yaml (a symlink whose target is missing or cannot be reached)"
mkdir -p "$HOME_DIR/walkclaude/a/b"
: > "$HOME_DIR/walkclaude/a/.claude"
cfg "$HOME_DIR/walkclaude"
wcheck "the walk goes on past a .claude that cannot be entered to a farther project config" \
  "$HOME_DIR/walkclaude/.claude/.ical/config.yaml" 0 "$HOME_DIR/walkclaude/a/b" \
  "ignoring $HOME_DIR/walkclaude/a/.claude/.ical/config.yaml ($HOME_DIR/walkclaude/a/.claude cannot be entered)"
# Nothing seen, nothing said: no .claude, or a .claude without .ical, or an .ical without config.yaml.
mkdir -p "$HOME_DIR/quiet/a/.claude" "$HOME_DIR/quiet/a/b/.claude/.ical" "$HOME_DIR/quiet/a/b/c"
wcheck "directories without a candidate config stay silent" "$USER_CFG" 0 "$HOME_DIR/quiet/a/b/c" ""
# The user-level candidate is reported the same way.
mv "$USER_CFG" "$USER_CFG.bak"; mkdir "$USER_CFG"
wcheck "a user-level config.yaml that is a directory is skipped with a warning" "" 1 "$HOME_DIR/empty/x" \
  "ignoring $USER_CFG (not a regular file)"
rmdir "$USER_CFG"; mv "$USER_CFG.bak" "$USER_CFG"

# Nothing anywhere: remove the user-level config.
rm "$USER_CFG"
check "no config anywhere prints nothing and exits 1" "" 1 "$HOME_DIR/empty/x"
check "outside \$HOME with no config anywhere exits 1" "" 1 "$ROOT"

# Bad start directory.
got="$(run "$ROOT/does-not-exist")"; rc=$?
if [ -z "$got" ] && [ "$rc" = 2 ]; then
  pass=$((pass + 1)); echo "ok   a missing start directory exits 2"
else
  fail=$((fail + 1)); printf 'FAIL a missing start directory exits 2\n     got [%s] rc=%s\n' "$got" "$rc"
fi

# --quotas (#327): only ~/.claude/.ical/quotas.yaml, no walk; 0 trusted, 1 absent, 3 present but not trusted.
qcheck() { # name expected-stdout expected-status home
  local name="$1" want="$2" want_rc="$3" h="$4" got rc
  got="$(cd "$HOME_DIR/Conf/2026/sub" && HOME="$h" bash "$HELPER" --quotas 2>/dev/null)"; rc=$?
  if [ "$got" = "$want" ] && [ "$rc" = "$want_rc" ]; then
    pass=$((pass + 1)); printf 'ok   %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL %s\n     want [%s] rc=%s\n     got  [%s] rc=%s\n' "$name" "$want" "$want_rc" "$got" "$rc"
  fi
}
QH="$ROOT/qhome"
mkdir -p "$QH/.claude/.ical"
qcheck "--quotas with no file exits 1" "" 1 "$QH"
mkdir -p "$HOME_DIR/Conf/.claude/.ical" && : > "$HOME_DIR/Conf/.claude/.ical/quotas.yaml"
qcheck "--quotas does not walk up from the working directory" "" 1 "$QH"
: > "$QH/.claude/.ical/quotas.yaml"
qcheck "--quotas finds the user-level file" "$QH/.claude/.ical/quotas.yaml" 0 "$QH"
chmod 666 "$QH/.claude/.ical/quotas.yaml"
qcheck "--quotas: a file writable by others exits 3" "" 3 "$QH"
chmod 644 "$QH/.claude/.ical/quotas.yaml"
chmod 775 "$QH/.claude/.ical"
qcheck "--quotas: a group-writable .ical directory exits 3" "" 3 "$QH"
chmod 755 "$QH/.claude/.ical"
rm "$QH/.claude/.ical/quotas.yaml"
ln -s "$ROOT/nowhere.yaml" "$QH/.claude/.ical/quotas.yaml"
qcheck "--quotas: a dangling symlink exits 3, not 1 (no new file over it)" "" 3 "$QH"
rm "$QH/.claude/.ical/quotas.yaml"
# The directory the skill would write a new file into is checked too (#327 verify round 1).
chmod 777 "$QH/.claude/.ical"
qcheck "--quotas: no file, but a world-writable .ical directory exits 3" "" 3 "$QH"
chmod 755 "$QH/.claude/.ical"
rmdir "$QH/.claude/.ical"
chmod 775 "$QH/.claude"
qcheck "--quotas: no .ical directory and a group-writable .claude exits 3" "" 3 "$QH"
chmod 755 "$QH/.claude"
qcheck "--quotas: no .ical directory under a trusted .claude exits 1" "" 1 "$QH"
mkdir -p "$QH/.claude/.ical"
# A symlinked file is judged by where it leads.
mkdir -p "$ROOT/qtarget/ok" "$ROOT/qtarget/wide"
: > "$ROOT/qtarget/ok/quotas.yaml"; : > "$ROOT/qtarget/wide/quotas.yaml"
chmod 777 "$ROOT/qtarget/wide"
ln -s "$ROOT/qtarget/wide/quotas.yaml" "$QH/.claude/.ical/quotas.yaml"
qcheck "--quotas: a symlink into a world-writable directory exits 3" "" 3 "$QH"
rm "$QH/.claude/.ical/quotas.yaml"
ln -s "$ROOT/qtarget/ok/quotas.yaml" "$QH/.claude/.ical/quotas.yaml"
qcheck "--quotas: a symlink into a trusted directory prints the target" "$ROOT/qtarget/ok/quotas.yaml" 0 "$QH"
chmod 755 "$ROOT/qtarget/wide"
# Round 2: a first declare where HOME has no .claude yet is judged by the nearest existing parent (HOME).
NEWH="$ROOT/newhome"; mkdir -p "$NEWH"
qcheck "--quotas: no .claude at all, trusted HOME exits 1" "" 1 "$NEWH"
chmod 777 "$NEWH"
qcheck "--quotas: no .claude at all, world-writable HOME exits 3" "" 3 "$NEWH"
chmod 755 "$NEWH"
# Round 2: a symlinked .ical with no file yet is judged at its physical path and that path's parent.
SH="$ROOT/symhome"; mkdir -p "$SH/.claude" "$ROOT/wideparent/ical"
chmod 777 "$ROOT/wideparent"; chmod 755 "$ROOT/wideparent/ical"
ln -s "$ROOT/wideparent/ical" "$SH/.claude/.ical"
qcheck "--quotas: .ical links into a world-writable parent exits 3" "" 3 "$SH"
chmod 755 "$ROOT/wideparent"
qcheck "--quotas: .ical links into a trusted parent exits 1" "" 1 "$SH"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
