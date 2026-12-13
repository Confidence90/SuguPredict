#!/usr/bin/env bash
# Sauvegarde chiffrée de la base PostgreSQL (SP-02).
#
# Variables :
#   DATABASE_URL                  base à sauvegarder (obligatoire)
#   SAUVEGARDE_DESTINATAIRE_GPG   identifiant de la clé publique GPG de chiffrement (obligatoire)
#   SAUVEGARDE_DOSSIER            dossier de destination (défaut : /var/backups/sugupredict)
#   SAUVEGARDE_RETENTION_JOURS    durée de conservation (défaut : 30)
#
# Seule la clé publique est présente sur le serveur : une fuite des fichiers de sauvegarde
# ne donne pas accès aux données. La clé privée est conservée hors du serveur.
set -euo pipefail

: "${DATABASE_URL:?DATABASE_URL manquant}"
: "${SAUVEGARDE_DESTINATAIRE_GPG:?SAUVEGARDE_DESTINATAIRE_GPG manquant}"
DOSSIER="${SAUVEGARDE_DOSSIER:-/var/backups/sugupredict}"
RETENTION="${SAUVEGARDE_RETENTION_JOURS:-30}"

umask 077
mkdir -p "$DOSSIER"
fichier="$DOSSIER/sugupredict-$(date -u +%Y%m%dT%H%M%SZ).dump.gpg"

pg_dump --format=custom --no-owner --no-privileges "$DATABASE_URL" \
  | gpg --batch --yes --trust-model always --encrypt \
        --recipient "$SAUVEGARDE_DESTINATAIRE_GPG" --output "$fichier.partiel"
mv "$fichier.partiel" "$fichier"

find "$DOSSIER" -name 'sugupredict-*.dump.gpg' -mtime +"$RETENTION" -delete
echo "Sauvegarde écrite : $fichier ($(du -h "$fichier" | cut -f1))"
