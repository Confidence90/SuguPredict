#!/usr/bin/env bash
# Restaure une sauvegarde chiffrée dans une base CIBLE (SP-02).
#
# Usage : scripts/restauration.sh FICHIER.dump.gpg URL_BASE_CIBLE [--forcer-production]
#
# La clé privée GPG doit être importée sur la machine qui restaure.
# Par sécurité, la restauration dans la base DATABASE_URL (production) est refusée sans
# --forcer-production.
set -euo pipefail

fichier="${1:?Usage : $0 FICHIER.dump.gpg URL_BASE_CIBLE [--forcer-production]}"
cible="${2:?Base cible manquante}"
forcer="${3:-}"

if [[ -n "${DATABASE_URL:-}" && "$cible" == "$DATABASE_URL" && "$forcer" != "--forcer-production" ]]; then
  echo "Refus : la cible est la base de production. Ajoutez --forcer-production si c'est voulu." >&2
  exit 2
fi

gpg --batch --decrypt "$fichier" \
  | pg_restore --clean --if-exists --no-owner --no-privileges --exit-on-error --dbname "$cible"
echo "Restauration terminée dans la base cible."
