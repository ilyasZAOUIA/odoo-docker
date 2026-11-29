#!/usr/bin/env bash
# Render config/odoo.conf from config/odoo.conf.example using the values in .env.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -f .env ]] || { echo "✖ .env introuvable : lancez 'cp .env.example .env' puis éditez-le." >&2; exit 1; }
# shellcheck source=/dev/null
source .env

: "${POSTGRES_PASSWORD:?POSTGRES_PASSWORD manquant dans .env}"
: "${ODOO_ADMIN_PASSWORD:?ODOO_ADMIN_PASSWORD manquant dans .env}"

if [[ "${POSTGRES_PASSWORD}" == "CHANGE_ME" || "${ODOO_ADMIN_PASSWORD}" == "CHANGE_ME" ]]; then
    echo "✖ Remplacez les valeurs CHANGE_ME dans .env avant de démarrer." >&2
    exit 1
fi
if [[ ! "${ODOO_ADMIN_PASSWORD}" =~ ^[A-Za-z0-9]+$ ]]; then
    echo "✖ ODOO_ADMIN_PASSWORD doit contenir uniquement des lettres et des chiffres." >&2
    exit 1
fi

sed "s/__ODOO_ADMIN_PASSWORD__/${ODOO_ADMIN_PASSWORD}/" config/odoo.conf.example > config/odoo.conf
chmod 644 config/odoo.conf
echo "✔ config/odoo.conf généré."
