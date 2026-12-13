# ADR-005 — Une base partagée, cloisonnée par boutique

Date : 13/12/2026 · Statut : proposé

## Contexte
Le MVP vise quelques dizaines de boutiques. Une base par boutique compliquerait les migrations,
les sauvegardes et la console admin. Le cahier des charges exige qu'aucune boutique ne voie les données
d'une autre.

## Décision
Un seul schéma PostgreSQL. Chaque table métier porte `boutique_id`. La boutique courante vient
uniquement du jeton d'authentification. Tous les modèles métier héritent d'un modèle de base dont le
gestionnaire exige une boutique (`Produit.objects.de_la_boutique(b)`) ; les vues DRF passent par un
mixin qui applique ce filtre.

## Conséquences
- Tests automatiques d'accès croisé sur chaque ressource (SP-04) : un membre de la boutique A reçoit 404
  sur tout objet de la boutique B.
- Index composites commençant par `boutique_id` sur les tables volumineuses (ventes, mouvements).
- Si le volume l'exige plus tard, la sécurité au niveau des lignes de PostgreSQL (RLS) pourra s'ajouter.
