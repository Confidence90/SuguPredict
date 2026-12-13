# Dossier de conception — MVP SuguPredict

Ce dossier traduit le *Backlog du MVP SuguPredict* (57 user stories, 181 points P0, 5 sprints) en décisions
de conception à valider pendant le sprint 0, avant le premier sprint de développement.

| Document | Contenu | Épopées |
| --- | --- | --- |
| [01 — Architecture](01-architecture.md) | Composants, organisation du dépôt, principes, environnements | E0 |
| [02 — Modèle de données](02-modele-de-donnees.md) | Entités, champs, règles de calcul | E1 à E10 |
| [03 — Rôles et permissions](03-roles-et-permissions.md) | Matrice des droits, PIN, désactivation | E1, E8 |
| [04 — Synchronisation](04-synchronisation.md) | File d'opérations, push / pull, conflits, plan de test | E6 |
| [05 — Contrat d'API](05-api.md) | Routes v1 par domaine et rôle | toutes |
| [06 — Écrans et parcours](06-ecrans-et-parcours.md) | Inventaire des écrans mobile et web, navigation | toutes |

Décisions d'architecture : [docs/adr](../adr/).

## Questions à trancher au sprint 0

- [ ] Appareil Android de référence pour les tests de performance.
- [ ] Fournisseur SMS, ou activation manuelle des comptes pendant le pilote.
- [ ] Commerces pilotes et type de commerce ciblé en premier.
- [ ] Hébergement de production et durée de conservation des données.
- [ ] Réutilisation ou non de briques du backend E-Sugu (authentification, comptes vendeurs).
- [ ] Validation des choix de [04 — Synchronisation](04-synchronisation.md), en particulier l'acceptation
      d'un stock négatif après synchronisation.
