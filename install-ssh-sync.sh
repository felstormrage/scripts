#!/usr/bin/env bash
set -euo pipefail

BIN_DIR="$HOME/.local/bin"
SYSTEMD_DIR="$HOME/.config/systemd/user"
SYNC_SCRIPT="$BIN_DIR/sync-ssh-keys.sh"

mkdir -p "$BIN_DIR" "$SYSTEMD_DIR"

# 1. Write the hardened sync script
cat << 'EOF' > "$SYNC_SCRIPT"
#!/usr/bin/env bash
set -euo pipefail

KEY_URL="https://github.com/felstormrage.keys"
SSH_DIR="$HOME/.ssh"
AUTH_KEYS="$SSH_DIR/authorized_keys"
TMP_FILE="$(mktemp)"

trap 'rm -f "$TMP_FILE"' EXIT

# Fail gracefully on network/HTTP errors without touching existing keys
if ! curl -fsSL --connect-timeout 10 --max-time 30 "$KEY_URL" -o "$TMP_FILE"; then
    echo "Warning: Failed to fetch $KEY_URL. Keeping existing authorized_keys." >&2
    exit 0
fi

# Reject empty responses
if [ ! -s "$TMP_FILE" ]; then
    echo "Warning: Empty response from $KEY_URL. Keeping existing authorized_keys." >&2
    exit 0
fi

# Validate that the file actually contains valid SSH public keys
if ! ssh-keygen -lf "$TMP_FILE" >/dev/null 2>&1; then
    echo "Warning: Response did not contain valid SSH keys. Keeping existing authorized_keys." >&2
    exit 0
fi

# Ensure ~/.ssh exists with strict permissions
mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

# Skip write if keys haven't changed
if [ -f "$AUTH_KEYS" ] && cmp -s "$TMP_FILE" "$AUTH_KEYS"; then
    exit 0
fi

# Atomically replace authorized_keys
chmod 600 "$TMP_FILE"
# Write through symlinks (e.g., Proxmox VE's /etc/pve/priv/authorized_keys)
if [ -L "$AUTH_KEYS" ]; then
    cat "$TMP_FILE" > "$AUTH_KEYS"
else
    chmod 600 "$TMP_FILE"
    mv -f "$TMP_FILE" "$AUTH_KEYS"
fi
EOF

chmod +x "$SYNC_SCRIPT"

# 2. Create the systemd service
cat << 'EOF' > "$SYSTEMD_DIR/ssh-key-sync.service"
[Unit]
Description=Sync SSH authorized_keys from GitHub
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=%h/.local/bin/sync-ssh-keys.sh
EOF

# 3. Create the systemd timer (1 min after boot, then every 60 mins)
cat << 'EOF' > "$SYSTEMD_DIR/ssh-key-sync.timer"
[Unit]
Description=Run SSH key sync on boot and every 60 minutes

[Timer]
OnBootSec=1min
OnUnitActiveSec=60min
Persistent=true

[Install]
WantedBy=timers.target
EOF

# 4. Enable linger so user timers run on boot before login
loginctl enable-linger "$USER" 2>/dev/null || true

# 5. Reload systemd, enable timer, and run initial sync
systemctl --user daemon-reload
systemctl --user enable --now ssh-key-sync.timer
"$SYNC_SCRIPT"

echo "Done. SSH key sync installed and active."
