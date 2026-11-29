#!/usr/bin/env bash
# Back up every PostgreSQL database and the Odoo filestore into ./backups.
# Keeps the 7 most recent backups of each kind.
set -euo pipefail
cd "$(dirname "$0")"

BACKUP_DIR="./backups"
KEEP=7
DATE=$(date +%Y%m%d_%H%M%S)
DB_CONTAINER="odoo-db"
FILESTORE_VOLUME="odoo-filestore"

GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
log()  { echo -e "${GREEN}[$(date +%H:%M:%S)] ✔ $1${NC}"; }
fail() { echo -e "${RED}[$(date +%H:%M:%S)] ✖ $1${NC}" >&2; exit 1; }

[[ -f .env ]] || fail "Fichier .env introuvable."
# shellcheck source=/dev/null
source .env
mkdir -p "${BACKUP_DIR}"

log "Sauvegarde de PostgreSQL..."
docker exec "${DB_CONTAINER}" pg_dumpall --clean --if-exists -U "${POSTGRES_USER}" \
    | gzip > "${BACKUP_DIR}/db_${DATE}.sql.gz" \
    || fail "Échec de la sauvegarde PostgreSQL."
log "Base sauvegardée : ${BACKUP_DIR}/db_${DATE}.sql.gz"

log "Sauvegarde du filestore..."
docker run --rm \
    -v "${FILESTORE_VOLUME}:/data:ro" \
    -v "$(pwd)/${BACKUP_DIR#./}:/backup" \
    alpine tar czf "/backup/filestore_${DATE}.tar.gz" -C /data . \
    || fail "Échec de la sauvegarde du filestore."
log "Filestore sauvegardé : ${BACKUP_DIR}/filestore_${DATE}.tar.gz"

log "Rotation : conservation des ${KEEP} dernières sauvegardes..."
for pattern in 'db_*.sql.gz' 'filestore_*.tar.gz'; do
    find "${BACKUP_DIR}" -maxdepth 1 -name "${pattern}" -printf '%T@ %p\n' \
        | sort -rn | tail -n +$((KEEP + 1)) | cut -d' ' -f2- | xargs -r rm --
done

log "Sauvegarde terminée."
