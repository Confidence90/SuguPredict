#!/usr/bin/env bash
# Test mensuel de restauration (SP-02) : restaure la dernière sauvegarde dans une base
# temporaire, compare le nombre de lignes des tables principales avec la base source, puis
# supprime la base temporaire.
#
# Variables : DATABASE_URL (source), SAUVEGARDE_DOSSIER, URL_SERVEUR_TEST (URL d'un serveur
# PostgreSQL où créer la base temporaire, ex. postgres://user:mdp@localhost:5432/postgres).
set -euo pipefail

: "${DATABASE_URL:?}" "${URL_SERVEUR_TEST:?}"
DOSSIER="${SAUVEGARDE_DOSSIER:-/var/backups/sugupredict}"
ici="$(cd "$(dirname "$0")" && pwd)"

derniere="$(ls -1t "$DOSSIER"/sugupredict-*.dump.gpg | head -n 1)"
base_test="sugupredict_test_restauration_$(date +%s)"
cible="${URL_SERVEUR_TEST%/*}/$base_test"

psql "$URL_SERVEUR_TEST" -qc "CREATE DATABASE $base_test"
trap 'psql "$URL_SERVEUR_TEST" -qc "DROP DATABASE IF EXISTS $base_test"' EXIT

"$ici/restauration.sh" "$derniere" "$cible"

ecart=0
for table in comptes_utilisateur boutiques_boutique boutiques_membre; do
  source_n="$(psql "$DATABASE_URL" -tAc "SELECT count(*) FROM $table")"
  restaure_n="$(psql "$cible" -tAc "SELECT count(*) FROM $table")"
  echo "$table : source=$source_n restaurée=$restaure_n"
  # La source peut avoir grandi depuis la sauvegarde ; la copie ne doit jamais avoir plus.
  if (( restaure_n > source_n )); then ecart=1; fi
done

if (( ecart )); then echo "ÉCHEC du test de restauration ($derniere)" >&2; exit 1; fi
echo "Test de restauration réussi : $derniere"
