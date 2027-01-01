#!/usr/bin/env bash
# Offline test: never touches the real user's systemd or OpenCode.
set -euo pipefail
project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/opencode-keepalive.XXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export XDG_CONFIG_HOME="$tmp/config"
export MOCK_LOG="$tmp/calls"
export MOCK_SLEEP_COUNT="$tmp/sleep-count"
mkdir -p "$HOME" "$tmp/bin"
export PATH="$tmp/bin:/usr/bin:/bin"

cat > "$tmp/bin/id" <<'MOCK'
#!/bin/bash
case "$1" in -u) echo 1000;; -un) echo testuser;; esac
MOCK
cat > "$tmp/bin/systemctl" <<'MOCK'
#!/bin/bash
printf 'systemctl %s\n' "$*" >> "$MOCK_LOG"
MOCK
cat > "$tmp/bin/loginctl" <<'MOCK'
#!/bin/bash
printf 'loginctl %s\n' "$*" >> "$MOCK_LOG"
if [[ "$1" == show-user ]]; then echo no; fi
MOCK
cat > "$tmp/bin/opencode" <<'MOCK'
#!/bin/bash
printf 'opencode %s\n' "$*" >> "$MOCK_LOG"
if [[ "$*" == "api get /api/info" && ! -e "$MOCK_SLEEP_COUNT" ]]; then exit 1; fi
MOCK
cat > "$tmp/bin/sleep" <<'MOCK'
#!/bin/bash
if [[ -e "$MOCK_SLEEP_COUNT" ]]; then exit 42; fi
touch "$MOCK_SLEEP_COUNT"
MOCK
chmod +x "$tmp/bin/"*

bash -n "$project/keepalive.sh"
bash "$project/keepalive.sh" --help >/dev/null
bash "$project/keepalive.sh" install
unit="$XDG_CONFIG_HOME/systemd/user/opencode-keepalive.service"
copy="$HOME/.local/share/opencode-keepalive/keepalive.sh"
[[ -f "$unit" && -x "$copy" ]]
grep -Fx 'WantedBy=default.target' "$unit"
grep -Fx 'Restart=always' "$unit"
grep -Fx 'loginctl enable-linger testuser' "$MOCK_LOG"
grep -Fx 'systemctl --user enable opencode-keepalive.service' "$MOCK_LOG"
grep -Fx 'systemctl --user restart opencode-keepalive.service' "$MOCK_LOG"
bash "$copy" install >/dev/null
rc=0
bash "$copy" watch > "$tmp/watch.log" 2>&1 || rc=$?
[[ "$rc" == 42 ]]
grep -F 'check/start failed (exit 1)' "$tmp/watch.log"
[[ "$(grep -Fxc 'opencode api get /api/info' "$MOCK_LOG")" == 2 ]]
bash "$copy" uninstall
[[ ! -e "$unit" && ! -e "$copy" ]]
grep -Fx 'systemctl --user disable --now opencode-keepalive.service' "$MOCK_LOG"
! grep -q 'disable-linger' "$MOCK_LOG"
echo 'PASS: install, repeat install, failed check/retry, uninstall'
