#!/usr/bin/env bash
# ==============================================================================
# 3-2-1 Backup Skript: Restic (Verschlüsselt) + Rclone Google Drive Sync
# ==============================================================================
set -euo pipefail

RESTIC_REPO="/mnt/backups/restic-repo"
RESTIC_PASSWORD_FILE="/etc/restic-password"
GDRIVE_REMOTE="gdrive:homeserver-backups/restic-repo"
TIMESTAMP=$(date +"%Y-%m-%d %H:%M:%S")

echo "=== [${TIMESTAMP}] Starte 3-2-1 Homeserver-Backup ==="

# 1. Lokales Restic-Backup erstellen (AES-256 verschlüsselt auf HDD2)
echo ">> Erstelle Restic Snapshot..."
restic backup \
    --repo "${RESTIC_REPO}" \
    --password-file "${RESTIC_PASSWORD_FILE}" \
    --exclude-caches \
    /home/hiqu \
    /var/lib/docker/volumes \
    --exclude "/home/hiqu/.cache" \
    --verbose

# 2. Alte Stände bereinigen (Retention: 7 Tage, 4 Wochen, 6 Monate)
echo ">> Bereinige alte Snapshots (Retention Policy)..."
restic forget \
    --repo "${RESTIC_REPO}" \
    --password-file "${RESTIC_PASSWORD_FILE}" \
    --keep-daily 7 \
    --keep-weekly 4 \
    --keep-monthly 6 \
    --prune

# 3. Verschlüsseltes Repository zu Google Drive spiegeln (Offsite)
echo ">> Spiegele verschlüsseltes Repository zu Google Drive..."
rclone sync "${RESTIC_REPO}" "${GDRIVE_REMOTE}" \
    --fast-list \
    --verbose

echo "=== Backup erfolgreich abgeschlossen! ==="
