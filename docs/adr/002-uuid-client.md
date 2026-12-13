# ADR-002 — Identifiants UUID générés sur le téléphone

Date : 13/12/2026 · Statut : proposé

## Contexte
Les ventes, réceptions et dépenses sont créées hors ligne. Un identifiant attribué par le serveur
n'existerait qu'après la synchronisation, et un renvoi après coupure risquerait de créer un doublon.

## Décision
Toute entité synchronisable et toute opération de la file reçoivent un UUID v4 sur l'appareil, au moment
de la saisie. Le serveur garde ces identifiants tels quels. L'UUID de l'opération est la clé primaire de
`OperationRecue` : une opération déjà reçue n'est jamais réappliquée.

## Conséquences
- Idempotence garantie par la base, pas par le code applicatif (critère de SP-62).
- Les liens entre objets créés hors ligne (vente → client créé hors ligne) fonctionnent sans renumérotation.
- Les identifiants ne sont pas ordonnés : l'ordre d'affichage se fait sur `occurred_at` ou sur le numéro de reçu.
