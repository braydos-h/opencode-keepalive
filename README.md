# OpenCode Keepalive

Keep OpenCode's **native background service** available on Linux without opening the desktop app, terminal UI, or a browser.

OpenCode's shared service is checked every 30 seconds by a small systemd user service. If the server is unavailable, the native OpenCode CLI starts it. Existing healthy compatible servers are reused, rather than starting a duplicate standalone server.

## Requirements

- Linux with systemd, systemd-logind, and a working user service manager.
- Bash and GNU coreutils.
- OpenCode with the shared-service CLI (`opencode service --help` and `opencode api --help` must work).
- Run as the ordinary Linux user who uses OpenCode, not as root. Enabling user lingering may require administrator authorization.

## Install

Clone this repository (authenticate to GitHub first if the repository is private), then run:

```sh
git clone https://github.com/braydos-h/opencode-keepalive.git
cd opencode-keepalive
bash keepalive.sh install
```

The installer finds OpenCode on your PATH, verifies its CLI, installs a local copy of itself, enables the systemd unit, and starts the watchdog immediately. It enables user lingering so startup happens at boot even before login and the service remains available after logout.

It uses OpenCode's own service and account configuration; it does not create a separate server, change the listening address, turn on remote access, or store any API credentials.

## Manage

| Action | Command |
| --- | --- |
| Watchdog status | `systemctl --user status opencode-keepalive.service` |
| OpenCode service status | `opencode service status` |
| Follow watchdog logs | `journalctl --user -u opencode-keepalive.service -f` |
| Pause watchdog | `systemctl --user stop opencode-keepalive.service` |
| Resume watchdog | `systemctl --user start opencode-keepalive.service` |
| Disable automatic startup | `systemctl --user disable --now opencode-keepalive.service` |
| Re-enable automatic startup | `systemctl --user enable --now opencode-keepalive.service` |

If you want OpenCode to stay stopped, stop the watchdog first, then run `opencode service stop`. Otherwise the next check can start it again.

## How it works

A long-running watchdog executes `opencode api get /api/info`. The OpenCode CLI discovers its native service and starts it if no healthy compatible service is available. The watchdog suppresses command output to avoid leaking response metadata and waits 30 seconds between completed checks. Each attempt has a 90-second timeout. If the watchdog exits unexpectedly, systemd restarts it after five seconds.

The user service runs without elevated privileges. Because processes started by the watchdog can belong to its systemd control group, stopping the watchdog may also stop a daemon it launched. A daemon started independently is not explicitly killed by this script.

The normal OpenCode default is a localhost-only service. Any existing OpenCode settings remain in effect.

See [OpenCode troubleshooting](https://opencode.ai/docs/troubleshooting/) for native service diagnostics and [systemd loginctl](https://www.freedesktop.org/software/systemd/man/latest/loginctl.html) for lingering.

## Update

After upgrading OpenCode or changing its installation path, run the installer again to refresh the saved executable and PATH:

```sh
bash keepalive.sh install
```

## Uninstall

```sh
bash keepalive.sh uninstall
```

You can also use the installed copy when the original checkout is no longer available:

```sh
bash ~/.local/share/opencode-keepalive/keepalive.sh uninstall
```

This stops and disables the watchdog, removes its files, and reloads systemd. OpenCode's own configuration and data are left intact. Lingering is intentionally left enabled in case other services rely on it. If you no longer need lingering for *any* user service, disable it separately with `loginctl disable-linger "$(id -un)"`.

## Tests

Run the offline test suite:

```sh
bash tests/test-install.sh
```

It uses mocked OpenCode and systemd commands to exercise installation, repeat installation, API-check retries, and uninstallation without changing the real machine.

## Troubleshooting

- An older OpenCode build that lacks the native shared service needs updating first.
- If the binary moved, re-run the installer from a shell where `opencode` is on PATH.
- If a boot-time check fails, inspect the watchdog journal and OpenCode's own logs. Provider credentials that exist only in an interactive shell are not automatically imported into the systemd service environment.
- If using WSL, systemd must be enabled; the watchdog runs while the distribution is running.

This is an unofficial utility, not affiliated with the OpenCode project.
