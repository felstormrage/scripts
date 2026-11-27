# scripts

Personal bootstrap and automation scripts for provisioning new VMs and Linux hosts.

## `install-ssh-sync.sh`

Automatically syncs `~/.ssh/authorized_keys` with [github.com/felstormrage.keys](https://github.com/felstormrage.keys) on boot and every 60 minutes using a user-level `systemd` timer.

### Quick Install

```bash
curl -fsSL [https://raw.githubusercontent.com/felstormrage/scripts/main/install-ssh-sync.sh](https://raw.githubusercontent.com/felstormrage/scripts/main/install-ssh-sync.sh) | bash
```

### What It Does

1. Installs the sync script to `~/.local/bin/sync-ssh-keys.sh`.
2. Creates user-level `systemd` units (`ssh-key-sync.service` and `ssh-key-sync.timer`) in `~/.config/systemd/user/`.
3. Enables user lingering (`loginctl enable-linger`) so the timer runs on boot even before login.
4. Runs an immediate sync and schedules subsequent runs every 60 minutes.

### Safety Guarantees

- **No lockouts:** Fails gracefully if GitHub is unreachable, times out, or returns an HTTP error—existing `authorized_keys` are never touched on failure.
- **Key validation:** Verifies the response is non-empty and passes `ssh-keygen -lf` before writing.
- **Atomic writes:** Only replaces `~/.ssh/authorized_keys` if the keys have actually changed, preserving strict `700`/`600` permissions.
- **No `sudo` required:** Runs entirely in user space.

### Verification & Logs

Check timer status:

```bash
systemctl --user list-timers ssh-key-sync.timer
```

View sync logs:

```bash
journalctl --user -u ssh-key-sync.service
```

Trigger a manual sync:

```bash
~/.local/bin/sync-ssh-keys.sh
```

### Uninstall

```bash
systemctl --user disable --now ssh-key-sync.timer
rm -f ~/.config/systemd/user/ssh-key-sync.{service,timer} ~/.local/bin/sync-ssh-keys.sh
systemctl --user daemon-reload
```