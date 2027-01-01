#!/usr/bin/env bash
# OpenCode Keepalive — maintain the native OpenCode background service.
set -euo pipefail

unit=opencode-keepalive.service
data_dir="$HOME/.local/share/opencode-keepalive"
unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
unit_file="$unit_dir/$unit"
interval=30
timeout_seconds=90

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"; }
regular_user() { [[ "$(id -u)" != 0 ]] || die 'Run as your normal user, not root or sudo.'; }

watch() {
    regular_user
    [[ -r "$data_dir/opencode-path" && -r "$data_dir/path" ]] || die 'Installation is incomplete. Run install again.'
    local opencode saved_path rc
    IFS= read -r opencode < "$data_dir/opencode-path"
    IFS= read -r saved_path < "$data_dir/path"
    export PATH="$saved_path:/usr/local/bin:/usr/bin:/bin"
    need timeout
    printf 'Watching the native OpenCode service every %s seconds.\n' "$interval"
    while true; do
        # This read-only command uses OpenCode's native discovery, checks
        # its API, and starts the shared daemon if it is not available.
        # Never log its response (it can contain service metadata).
        if timeout --foreground --kill-after=5s "${timeout_seconds}s" "$opencode" api get /api/info >/dev/null 2>&1; then
            :
        else
            rc=$?
            printf 'OpenCode API check/start failed (exit %s); retrying in %ss.\n' "$rc" "$interval" >&2
        fi
        sleep "$interval"
    done
}

install_service() {
    regular_user
    need systemctl
    need loginctl
    need timeout
    local binary username script
    binary="$(type -P opencode)" || die 'Install OpenCode and place its CLI on your PATH first.'
    [[ "$binary" = /* ]] || binary="$PWD/$binary"
    [[ -x "$binary" ]] || die "Not executable: $binary"
    # Verify that the installed CLI supports native shared-service commands.
    timeout 20s "$binary" service --help >/dev/null 2>&1 || die 'This OpenCode version does not support the required service command.'
    timeout 20s "$binary" api --help >/dev/null 2>&1 || die 'This OpenCode version does not support the required api command.'
    systemctl --user show-environment >/dev/null || die 'A working systemd user manager is required; run from your user session.'
    username="$(id -un)"
    if [[ "$(loginctl show-user "$username" -p Linger --value 2>/dev/null || true)" != yes ]]; then
        printf 'Enabling systemd linger so the watcher runs before login and after logout.\n'
        if ! loginctl enable-linger "$username"; then
            need sudo
            sudo loginctl enable-linger "$username" || die 'Could not enable boot startup.'
        fi
    fi

    umask 077
    mkdir -p "$data_dir" "$unit_dir"
    script="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/$(basename -- "${BASH_SOURCE[0]}")"
    if [[ ! "$script" -ef "$data_dir/keepalive.sh" ]]; then
        install -m 700 -- "$script" "$data_dir/keepalive.sh"
    fi
    printf '%s\n' "$binary" > "$data_dir/opencode-path"
    printf '%s\n' "$PATH" > "$data_dir/path"

    cat > "$unit_file" <<'UNIT'
[Unit]
Description=OpenCode Keepalive (native background service)
After=network.target
StartLimitIntervalSec=0

[Service]
Type=simple
ExecStart=/bin/bash "%h/.local/share/opencode-keepalive/keepalive.sh" watch
WorkingDirectory=%h
Restart=always
RestartSec=5s
TimeoutStopSec=15s
StandardInput=null

[Install]
WantedBy=default.target
UNIT

    systemctl --user daemon-reload
    systemctl --user enable "$unit"
    systemctl --user restart "$unit"
    printf '\nInstalled and enabled %s.\n' "$unit"
    printf 'Status: systemctl --user status %s\n' "$unit"
    printf 'Logs:   journalctl --user -u %s -f\n' "$unit"
}

uninstall_service() {
    regular_user
    need systemctl
    if [[ -e "$unit_file" ]]; then
        systemctl --user disable --now "$unit"
        rm -f -- "$unit_file"
        systemctl --user daemon-reload
    fi
    rm -f -- "$data_dir/keepalive.sh" "$data_dir/opencode-path" "$data_dir/path"
    rmdir -- "$data_dir" 2>/dev/null || true
    printf 'OpenCode Keepalive removed. OpenCode itself and its configuration were not deleted.\n'
    printf 'User lingering remains enabled because other user services may need it.\n'
}

usage() {
    printf 'Usage: bash %s [install|uninstall|status|logs|help]\n' "$0"
    printf 'Default: install. Run as the user who owns the OpenCode service.\n'
}

case "${1:-install}" in
    install) install_service ;;
    uninstall) uninstall_service ;;
    status) systemctl --user status "$unit" ;;
    logs) journalctl --user -u "$unit" -f ;;
    watch) watch ;;
    help|-h|--help) usage ;;
    *) usage >&2; exit 2 ;;
esac
