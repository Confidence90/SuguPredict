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

## Décisions du sprint 0

| Sujet | Décision | Date |
| --- | --- | --- |
| Appareil Android de référence | **Infinix Note 11** : tests de performance (ouverture des écrans en moins de 3 s, recherche en moins de 1 s) et test de synchronisation de 48 h | 13/12/2026 |
| Vérification des comptes | **Activation manuelle** par l'admin plateforme pendant le pilote (`SMS_BACKEND=aucun`) ; pas de fournisseur SMS | 13/12/2026 |
| Réutilisation du backend E-Sugu | **Non** : SuguPredict a son propre backend, ses propres comptes et sa propre authentification | 13/12/2026 |
| Choix de [04 — Synchronisation](04-synchronisation.md) | **Validés**, y compris l'acceptation d'un stock négatif après synchronisation, signalé au gérant | 13/12/2026 |

## Questions encore ouvertes

- [ ] Liste des commerces pilotes et type de commerce ciblé en premier (accord de principe donné ; noms et type à préciser).
- [ ] Hébergement de production, domaine et durée de conservation des données.
