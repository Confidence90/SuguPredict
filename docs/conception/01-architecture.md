# 01 — Architecture générale

Statut : proposition pour validation au sprint 0 · Source : *Backlog du MVP SuguPredict* et cahier des charges, projet 1.

## Vue d'ensemble

SuguPredict se compose de trois applications et d'un serveur unique. Le téléphone du commerce est la
source de saisie : il fonctionne seul et synchronise ses opérations avec le serveur dès que le réseau revient.

```mermaid
flowchart LR
    subgraph Boutique["Boutique (Android, hors ligne possible)"]
        APP["App mobile Flutter<br/>caisse, stock, dépenses"]
        DB[("Base locale<br/>Drift / SQLite")]
        OUT[["File d'opérations<br/>(outbox)"]]
        APP --> DB
        APP --> OUT
    end

    subgraph Serveur["Serveur SuguPredict"]
        API["API Django REST<br/>/api/v1"]
        SYNC["Moteur de synchronisation<br/>push / pull"]
        WORK["Tâches asynchrones<br/>Celery"]
        PG[("PostgreSQL")]
        RD[("Redis")]
        API --- SYNC
        API --> PG
        SYNC --> PG
        WORK --> PG
        WORK --- RD
        API --- RD
    end

    WEB["Console web React<br/>gérant, comptable, admin plateforme"]

    OUT -- "HTTPS : push des opérations" --> SYNC
    SYNC -- "HTTPS : pull des changements" --> DB
    WEB -- HTTPS --> API
```

| Composant | Technologie | Rôle |
| --- | --- | --- |
| App mobile | Flutter, Drift (SQLite), Riverpod, Dio | Caisse, catalogue, stock, dépenses, dettes, tableau de bord du jour. Fonctionne sans réseau. |
| Console web | React + Vite, TypeScript | Rapports, exports, journal d'audit, gestion des employés ; espace admin plateforme. |
| API | Django 5, Django REST Framework, SimpleJWT, drf-spectacular | Comptes, référentiels, rapports, synchronisation. Documentation OpenAPI. |
| Tâches | Celery + Redis | Alertes, agrégats journaliers, exports PDF, rappels de fin d'essai. |
| Données | PostgreSQL 16 | Source de vérité côté serveur. |
| Exploitation | Docker Compose, GitHub Actions, Sentry | Environnements dev / préprod / prod, CI, suivi des erreurs. |

## Organisation du dépôt (monorepo)

```
sugupredict/
├── backend/          API Django (apps : comptes, boutiques, catalogue, ventes, stock,
│                     finance, sync, audit, rapports, plateforme)
├── mobile/           Application Flutter
├── admin-web/        Console React
├── docs/
│   ├── conception/   Ce dossier
│   └── adr/          Décisions d'architecture
├── docker-compose.yml
└── .github/workflows/
```

Voir [ADR-001](../adr/001-monorepo.md).

## Principes structurants

1. **Hors ligne d'abord.** Toute opération de caisse ou de stock s'écrit d'abord dans la base locale, puis part
   dans une file d'attente. L'interface ne dépend jamais d'une réponse réseau pour valider une vente.
   Détails : [04 — Synchronisation](04-synchronisation.md).
2. **Identifiants générés par le client.** Chaque enregistrement synchronisable reçoit un UUID sur le
   téléphone. Le serveur s'en sert pour garantir qu'une opération n'est appliquée qu'une fois
   ([ADR-002](../adr/002-uuid-client.md)).
3. **Le stock est un journal de mouvements.** On n'écrase jamais une quantité : on ajoute un mouvement
   (vente, réception, ajustement, inventaire, annulation). La quantité disponible est la somme des mouvements
   ([ADR-003](../adr/003-stock-journal-mouvements.md)). Deux téléphones hors ligne ne peuvent donc pas
   s'écraser mutuellement.
4. **Montants entiers en FCFA.** Le franc CFA n'a pas de subdivision : tous les montants sont des entiers
   ([ADR-004](../adr/004-montants-entiers-fcfa.md)).
5. **Une seule base, cloisonnée par boutique.** Chaque table métier porte `boutique_id` ; l'API filtre
   systématiquement sur la boutique du jeton ([ADR-005](../adr/005-cloisonnement-par-boutique.md)).
6. **Paiements déclarés, jamais confirmés.** Le MVP enregistre le mode de règlement annoncé par le caissier.
   Aucune confirmation de paiement n'est simulée.
7. **Traçabilité.** Les opérations sensibles écrivent leur entrée de journal d'audit dans la même transaction
   que l'opération elle-même.

## Architecture de l'application mobile

```
mobile/lib/
├── app/              Démarrage, thème, routes (go_router), injection (Riverpod)
├── core/             Formats FCFA et dates Africa/Bamako, erreurs, journalisation
├── data/
│   ├── local/        Tables Drift, DAO, migrations
│   ├── remote/       Client API (Dio), modèles JSON
│   └── sync/         Outbox, moteur push/pull, résolution des conflits
├── domain/           Règles métier pures : panier, remises, CUMP, solde client, caisse
└── features/         Un dossier par écran ou parcours (caisse, catalogue, stock, dettes…)
```

- La couche `domain` ne connaît ni Flutter ni la base : elle est testée en tests unitaires purs.
- Les écrans lisent la base locale par des flux (`watch`) : quand la synchronisation apporte des changements,
  l'affichage se met à jour sans rechargement.
- Le moteur de synchronisation tourne au premier plan (au retour du réseau, à l'ouverture, toutes les
  2 minutes) et, si Android le permet, en tâche périodique via WorkManager.

## Architecture du backend

Une application Django par domaine, chacune avec `models.py`, `serializers.py`, `views.py`, `services.py`
(logique métier transactionnelle) et `tests/`.

| App | Contenu | Stories |
| --- | --- | --- |
| `comptes` | Utilisateur, inscription, connexion, appareils, PIN | SP-10, SP-14, SP-15 |
| `boutiques` | Boutique, membres, rôles, permissions | SP-11, SP-12, SP-13, SP-04 |
| `catalogue` | Catégorie, unité, produit, fournisseur | SP-20 à SP-24, SP-46 |
| `ventes` | Vente, ligne, règlement déclaré, client, annulation | SP-30 à SP-35 |
| `stock` | Mouvement, réception, ajustement, inventaire, alerte | SP-40 à SP-45 |
| `finance` | Dépense, remboursement, clôture de caisse | SP-50 à SP-54 |
| `sync` | Opérations reçues, journal des changements, push / pull | SP-60 à SP-65 |
| `audit` | Journal d'audit | SP-80, SP-81 |
| `rapports` | Tableau de bord, ventes par période, exports | SP-70 à SP-73 |
| `plateforme` | Admin plateforme, essais, abonnements, événements d'usage | SP-90 à SP-92, SP-100 |

Règle : **les vues n'écrivent jamais directement en base**. Elles appellent un service
(`ventes.services.enregistrer_vente(...)`) que la synchronisation appelle aussi. Une vente reçue par synchronisation
et une vente saisie sur la console passent donc par exactement le même code.

## Environnements

| Environnement | Usage | Données |
| --- | --- | --- |
| dev | Poste développeur, `docker compose up` | Jeu de données de démonstration |
| préprod | Démonstrations de fin de sprint, recette | Copie anonymisée ou jeu de test |
| prod | Commerces pilotes | Réelles, sauvegarde chiffrée quotidienne |

## Exigences non fonctionnelles et réponse de conception

| Exigence | Réponse |
| --- | --- |
| Écrans usuels ouverts en moins de 3 s (sur Infinix Note 11) | Lecture locale (SQLite) ; aucun appel réseau sur le chemin de la caisse. |
| Recherche produit en moins de 1 s sur 1 000 produits | Index SQLite sur le nom normalisé (sans accents, minuscules). |
| Synchronisation idempotente | UUID d'opération + table `OperationRecue` avec contrainte d'unicité. |
| Cloisonnement des boutiques | Gestionnaire de requêtes filtré + permission DRF + tests d'accès croisé. |
| Sauvegardes chiffrées | `pg_dump` quotidien chiffré, conservé 30 jours, restauration testée chaque mois. |
| Sécurité des comptes | Mots de passe hachés (Argon2), JWT de 15 min + jeton de rafraîchissement révocable, MFA admin. |
