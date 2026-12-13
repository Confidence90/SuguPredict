# ADR-001 — Un seul dépôt pour le backend, le mobile et la console web

Date : 13/12/2026 · Statut : proposé

## Contexte
L'équipe du MVP est petite (2 à 3 développeurs). Le contrat d'API et le format des opérations de
synchronisation évoluent en même temps côté serveur et côté mobile.

## Décision
Un monorepo `sugupredict` avec `backend/`, `mobile/`, `admin-web/` et `docs/`. La CI lance seulement les jobs
du dossier modifié.

## Conséquences
- Une modification du format d'une opération et son traitement serveur arrivent dans la même pull request.
- Les versions de l'app mobile publiée et de l'API doivent rester compatibles : le serveur accepte les
  opérations de la version N et N−1 de l'app.
