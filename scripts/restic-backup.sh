#!/usr/bin/env bash
# ==============================================================================
# Restic Backup Skript: Sicheres, verschlüsseltes Backup auf die 2-TB-Festplatte
# ==============================================================================
set -euo pipefail

# Konfiguration
BACKUP_TARGET="/mnt/hdd1/restic-repo"
BACKUP_SOURCE="/home/hiqu/dmz-stack"
# RESTIC_PASSWORD_FILE="/etc/restic-password"

echo "=== [$(date +'%Y-%m-%d %H:%M:%S')] Starte Restic Backup ==="

# 1. Repository initialisieren, falls noch nicht vorhanden
if [ ! -d "${BACKUP_TARGET}/config" ]; then
    echo "Initialisiere Restic-Repository unter ${BACKUP_TARGET}..."
    restic init --repo "${BACKUP_TARGET}"
fi

# 2. Backup ausführen
echo "Erstelle Snapshot von ${BACKUP_SOURCE}..."
restic backup "${BACKUP_SOURCE}" \
    --repo "${BACKUP_TARGET}" \
    --exclude-caches \
    --verbose

# 3. Retention Policy: Alte Snapshots aufräumen
echo "Bereinige alte Snapshots..."
restic forget \
    --repo "${BACKUP_TARGET}" \
    --keep-daily 7 \
    --keep-weekly 4 \
    --keep-monthly 6 \
    --prune

echo "=== Backup erfolgreich abgeschlossen ==="
