# OpenCode Keepalive

A simple Linux watchdog for users who use `opencode pair --remote` and want their OpenCode server to come back online automatically after crashes and reboots.

- Checks OpenCode every 30 seconds and starts it if needed.
- Runs automatically at boot, without opening the OpenCode UI.
- Uses your existing OpenCode settings, including remote pairing.

## Install

Requires Linux with systemd and a recent version of OpenCode. Run as your normal user.

```bash
git clone https://github.com/braydos-h/opencode-keepalive.git
cd opencode-keepalive
bash keepalive.sh install
```

## Commands

```bash
bash keepalive.sh status     # Check status
bash keepalive.sh logs       # View logs
bash keepalive.sh uninstall  # Remove the watchdog
```
