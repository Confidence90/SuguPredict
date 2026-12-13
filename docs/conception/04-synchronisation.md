# 04 — Mode hors ligne et synchronisation

Statut : **validé le 13/12/2026** · Épopée E6 (SP-60 à SP-65) · Partie la plus risquée du MVP.

## Objectif

Un caissier vend toute la journée sans réseau. Au retour du réseau, chaque opération arrive sur le serveur
**une fois et une seule**, les stocks de tous les téléphones de la boutique convergent vers la même valeur,
et rien n'est perdu même si l'application est fermée ou le téléphone redémarré.

## Deux flux séparés

| Flux | Sens | Contenu | Curseur |
| --- | --- | --- | --- |
| **Push** | appareil → serveur | Opérations métier saisies sur le téléphone (vente, réception…) | UUID de chaque opération |
| **Pull** | serveur → appareil | État à jour des entités modifiées (produits, stocks, clients…) | `seq` du journal `Changement` |

On n'envoie pas des « lignes de table modifiées » mais des **opérations métier** (`vente.enregistrer`).
Le serveur les rejoue avec les mêmes services que l'API web : il vérifie les droits, recalcule les totaux,
écrit les mouvements de stock et l'audit.

## File d'opérations (outbox) sur le téléphone

Table locale `outbox` :

| Champ | Note |
| --- | --- |
| op_id | UUID v4, généré une fois, jamais régénéré |
| type | `vente.enregistrer`, `vente.annuler`, `reception.enregistrer`, `stock.ajuster`, `inventaire.compter`, `inventaire.valider`, `depense.enregistrer`, `remboursement.enregistrer`, `caisse.cloturer`, `produit.enregistrer`, `client.enregistrer`… |
| payload | JSON complet de l'opération (avec les UUID des objets créés) |
| membre_id, appareil_id | auteur |
| occurred_at | heure de l'appareil |
| sequence_locale | entier croissant : ordre d'envoi |
| etat | `en_attente`, `envoyee`, `appliquee`, `rejetee` |
| tentatives, derniere_erreur | |

La saisie d'une vente fait, **dans une seule transaction SQLite** :
1. l'écriture de la vente, des lignes et des règlements dans les tables locales ;
2. l'écriture des mouvements de stock locaux (le stock affiché baisse tout de suite) ;
3. l'ajout de l'opération dans `outbox`.

Si l'application plante entre deux étapes, rien n'est écrit : pas de vente sans opération, pas d'opération sans
vente.

## Protocole de push

```mermaid
sequenceDiagram
    participant A as App (outbox)
    participant S as Serveur /sync/push
    participant DB as PostgreSQL

    A->>S: POST lot de 1 à 50 opérations (ordre sequence_locale)
    loop pour chaque opération
        S->>DB: BEGIN
        S->>DB: INSERT OperationRecue(op_id) — unique
        alt op_id déjà présent
            S-->>S: statut = doublon (renvoie le résultat initial)
        else nouvelle opération
            S->>S: vérifie droits, membre actif, cohérence
            S->>DB: écrit vente, mouvements, audit, Changement
            S-->>S: statut = appliquee
        end
        S->>DB: COMMIT (ou ROLLBACK → statut = rejetee + motif)
    end
    S-->>A: 200 + statut par op_id
    A->>A: marque appliquee / rejetee ; garde les rejetées pour le gérant
```

Requête :

```json
POST /api/v1/sync/push
{
  "appareil_id": "8f1c…",
  "operations": [
    {
      "op_id": "3b2e…",
      "type": "vente.enregistrer",
      "occurred_at": "2027-02-03T10:41:07Z",
      "membre_id": "a71d…",
      "payload": {
        "vente_id": "c9a0…",
        "numero": "C2-000153",
        "client_id": null,
        "lignes": [
          {"ligne_id": "…", "produit_id": "…", "quantite": "2.000", "prix_unitaire": 600}
        ],
        "remise": 0,
        "reglements": [{"reglement_id": "…", "mode": "especes", "montant": 1200}],
        "montant_credit": 0
      }
    }
  ]
}
```

Réponse :

```json
{
  "resultats": [
    {"op_id": "3b2e…", "statut": "appliquee"},
    {"op_id": "77aa…", "statut": "doublon"},
    {"op_id": "91fe…", "statut": "rejetee", "motif": "permission_refusee", "detail": "…"}
  ],
  "seq_serveur": 18452
}
```

Règles :

- **Idempotence** : `OperationRecue.op_id` est une clé primaire. Une deuxième tentative avec le même `op_id`
  ne fait rien et renvoie `doublon` ; l'appareil la traite comme appliquée (critère de SP-62).
- **Une transaction par opération** : une opération rejetée n'empêche pas les suivantes.
- **Ordre** : les opérations sont envoyées dans l'ordre `sequence_locale`. Si une opération dépend d'un objet
  pas encore connu du serveur (vente d'un produit créé hors ligne), l'opération de création la précède
  forcément dans la file.
- **Reprise** : en cas de coupure pendant l'envoi, l'appareil renvoie tout le lot ; les opérations déjà
  appliquées reviennent en `doublon`.
- **Réessais** : délai exponentiel (5 s, 30 s, 2 min, 10 min, puis toutes les 10 min) pour les erreurs réseau
  ou 5xx. Une réponse `rejetee` n'est **jamais** renvoyée automatiquement.

### Motifs de rejet

| Motif | Exemple | Ce que voit le gérant |
| --- | --- | --- |
| `permission_refusee` | Remise au-delà du plafond sans PIN gérant | La vente concernée et son auteur |
| `membre_inactif` | Opération datée après la désactivation | L'employé et l'heure |
| `donnees_invalides` | Total incohérent, produit inconnu | Le détail technique, pour le support |
| `conflit_version` | Modification d'un produit déjà modifié ailleurs | Voir résolution des conflits |

Les rejets apparaissent dans un écran « Opérations à vérifier » du gérant (SP-64) ; aucun ne disparaît
silencieusement.

## Protocole de pull

```
GET /api/v1/sync/pull?depuis=18300&limite=500
→ { "changements": [ {"seq": 18301, "entite": "produit", "id": "…", "operation": "upsert",
                      "version": 7, "donnees": {…}}, … ],
    "seq_max": 18452, "encore": false }
```

- L'appareil garde `dernier_seq` et le renvoie ; le serveur renvoie les entités modifiées depuis, état complet.
- Entités tirées : boutique, membres (sans mot de passe), catégories, unités, produits, stocks, fournisseurs,
  clients et soldes, ventes des 7 derniers jours (pour l'historique et les annulations), alertes.
- **Premier lancement** sur un appareil : `depuis=0` → instantané complet de la boutique, paginé.
- Le pull suit toujours un push réussi : l'appareil reçoit ainsi le stock recalculé par le serveur, qui
  intègre les ventes des autres téléphones.

## Résolution des conflits

| Donnée | Stratégie | Pourquoi |
| --- | --- | --- |
| Stock | **Aucun conflit possible** : chaque téléphone ajoute des mouvements, le serveur les cumule. | Le stock est un journal ([ADR-003](../adr/003-stock-journal-mouvements.md)). |
| Ventes, réceptions, dépenses, remboursements | **Aucun conflit** : objets créés une fois, jamais modifiés (seulement annulés). | Chaque objet a son propre UUID. |
| Annulation d'une vente | Première annulation reçue gagne ; la deuxième revient en `doublon` logique. | Une vente ne s'annule qu'une fois. |
| Produit, client, fournisseur (référentiels) | **La dernière modification du gérant l'emporte**, champ par champ ; le conflit est inscrit au journal d'audit. | Seul le gérant modifie le catalogue ; cas rare. |
| Inventaire | Un seul inventaire `en_cours` par catégorie ; un deuxième est refusé avec `conflit_version`. | Évite deux comptages concurrents. |

Mise en œuvre des référentiels : l'opération porte `version_base`. Si `version_base` = version serveur,
on applique. Sinon on applique quand même les champs modifiés par l'opération (si l'auteur est gérant),
on incrémente la version et on écrit `sync.conflit` dans l'audit avec les deux valeurs.

## Stock négatif

Hors ligne, deux caissiers peuvent vendre la dernière unité en même temps. Le MVP **accepte un stock
négatif** plutôt que de bloquer une vente déjà faite au client : le produit apparaît en alerte « stock
négatif, vérifier ou faire un inventaire ». Bloquer la vente au comptoir serait pire pour le commerçant.

## Numérotation des reçus hors ligne

Format `{prefixe_membre}-{compteur}` : `C2-000153`. Le préfixe est attribué par le serveur à la création du
membre ; le compteur est local à l'appareil et persistant. Le numéro est donc unique sans appel réseau.
Si un membre change de téléphone, le serveur renvoie au premier pull le dernier compteur connu pour ce préfixe.

## Horloge

- `occurred_at` vient de l'appareil ; le serveur enregistre aussi `received_at`.
- Si l'écart entre l'heure de l'appareil et celle du serveur dépasse 10 minutes (mesuré à chaque échange),
  l'application affiche un avertissement « l'heure du téléphone est incorrecte ».
- Les rapports utilisent `occurred_at`, sauf s'il est dans le futur de plus de 10 minutes : on prend alors
  `received_at` et on le signale.

## Indicateur de synchronisation (SP-64)

Bandeau discret en haut de l'écran :

| État | Affichage |
| --- | --- |
| En ligne, file vide | « À jour · 10:42 » |
| En ligne, envoi en cours | « Envoi de 12 opérations… » |
| Hors ligne | « Hors ligne · 12 opérations en attente · dernière synchro 09:15 » |
| Rejets à vérifier | Pastille rouge sur « Opérations à vérifier » (gérant) |

## Plan de test de la synchronisation (SP-65)

| N° | Scénario | Attendu |
| --- | --- | --- |
| T1 | 1 téléphone, 50 ventes en mode avion, reconnexion | 50 ventes sur le serveur, stocks identiques |
| T2 | Coupure réseau au milieu d'un lot de 50 | Renvoi du lot ; 0 doublon |
| T3 | Application tuée pendant l'envoi, puis relancée | Reprise ; 0 perte, 0 doublon |
| T4 | 2 téléphones hors ligne vendent le même produit | Stock serveur = stock initial − total des deux ; identique sur les 2 téléphones après pull |
| T5 | Gérant modifie un prix sur la console pendant qu'un téléphone est hors ligne | La vente garde le prix appliqué au comptoir ; le nouveau prix arrive au pull |
| T6 | Employé désactivé pendant que son téléphone est hors ligne | Ventes antérieures acceptées, postérieures rejetées et visibles par le gérant |
| T7 | **Test de 48 h** : 2 téléphones, 200 opérations hors ligne, coupures aléatoires | 0 perte, 0 doublon, stocks identiques serveur / téléphones |

Les scénarios T1 à T6 sont automatisés côté serveur (tests d'intégration de `/sync/push` avec opérations
rejouées) ; T7 est joué à la main sur deux Infinix Note 11 (appareil de référence) avant le pilote.

Sprint 5 : T7 est aussi simulé côté serveur (`backend/tests/test_fiabilite_synchro.py`) : 200 opérations
datées sur 48 h, deux appareils, envoi par lots entrelacés, lots renvoyés en entier ou en partie.
Vérifiés : aucune perte, aucun doublon, stock = stock initial + mouvements, dettes clients exactes.
La campagne sur les deux téléphones physiques reste à jouer et à consigner (date, version de l'APK,
nombre d'opérations, écarts constatés) avant l'ouverture du pilote.
