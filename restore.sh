#!/usr/bin/env bash
# Restore a backup made by backup.sh.
# Usage: ./restore.sh <db_xxx.sql.gz> <filestore_xxx.tar.gz> [--yes]
set -euo pipefail
cd "$(dirname "$0")"

DB_CONTAINER="odoo-db"
FILESTORE_VOLUME="odoo-filestore"

GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
log()  { echo -e "${GREEN}[$(date +%H:%M:%S)] ✔ $1${NC}"; }
warn() { echo -e "${YELLOW}[$(date +%H:%M:%S)] ⚠ $1${NC}"; }
fail() { echo -e "${RED}[$(date +%H:%M:%S)] ✖ $1${NC}" >&2; exit 1; }

[[ $# -ge 2 ]] || fail "Usage : ./restore.sh <db_xxx.sql.gz> <filestore_xxx.tar.gz> [--yes]"
DB_BACKUP="$(realpath "$1")"
FS_BACKUP="$(realpath "$2")"
[[ -f "${DB_BACKUP}" ]] || fail "Introuvable : $1"
[[ -f "${FS_BACKUP}" ]] || fail "Introuvable : $2"

[[ -f .env ]] || fail "Fichier .env introuvable."
# shellcheck source=/dev/null
source .env

if [[ "${3:-}" != "--yes" ]]; then
    warn "Toutes les données actuelles (bases et filestore) seront écrasées."
    read -rp "  Confirmer ? (oui/non) : " CONFIRM
    [[ "${CONFIRM}" == "oui" ]] || fail "Restauration annulée."
fi

log "Arrêt d'Odoo..."
docker compose stop odoo

log "Restauration de PostgreSQL..."
# Connected to template1 so the dump can drop and recreate the other databases.
gunzip -c "${DB_BACKUP}" \
    | docker exec -i "${DB_CONTAINER}" psql -q -U "${POSTGRES_USER}" -d template1 >/dev/null \
    || fail "Échec de la restauration PostgreSQL."

log "Restauration du filestore..."
docker run --rm \
    -v "${FILESTORE_VOLUME}:/data" \
    -v "$(dirname "${FS_BACKUP}"):/backup:ro" \
    alpine sh -c "find /data -mindepth 1 -delete && tar xzf '/backup/$(basename "${FS_BACKUP}")' -C /data" \
    || fail "Échec de la restauration du filestore."

log "Redémarrage d'Odoo..."
docker compose start odoo
log "Restauration terminée."
