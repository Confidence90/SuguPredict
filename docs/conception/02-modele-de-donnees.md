# 02 — Modèle de données

Statut : proposition · Couvre les épopées E1 à E10 du backlog.

## Conventions

| Règle | Détail |
| --- | --- |
| Identifiant | `id` UUID généré par le client pour toute entité synchronisable ; par le serveur pour les autres. |
| Cloisonnement | Toute table métier porte `boutique_id` (non nul, indexé). |
| Montants | Entier `BIGINT` en FCFA. Jamais de flottant. |
| Quantités | `NUMERIC(12,3)` : permet le kg et le litre ; une pièce vaut `1.000`. |
| Dates | `occurred_at` = heure de l'événement sur l'appareil (UTC) ; `received_at` = réception serveur. Affichage au fuseau Africa/Bamako (UTC+0, sans heure d'été). |
| Version | `version` entier incrémenté à chaque modification des référentiels (produit, client…). |
| Suppression | Logique (`archive = vrai`) pour les référentiels ; les ventes, mouvements et écritures ne sont jamais supprimés, seulement annulés. |
| Auteur | `cree_par` (membre) et `appareil_id` sur chaque écriture issue du terrain. |

## Diagramme entité-association

```mermaid
erDiagram
    UTILISATEUR ||--o{ MEMBRE : "travaille dans"
    BOUTIQUE ||--o{ MEMBRE : emploie
    BOUTIQUE ||--o{ APPAREIL : "utilise"
    MEMBRE ||--o{ APPAREIL : "connecté sur"

    BOUTIQUE ||--o{ CATEGORIE : ""
    BOUTIQUE ||--o{ UNITE : ""
    BOUTIQUE ||--o{ PRODUIT : ""
    CATEGORIE ||--o{ PRODUIT : classe
    UNITE ||--o{ PRODUIT : "se vend en"
    BOUTIQUE ||--o{ FOURNISSEUR : ""
    BOUTIQUE ||--o{ CLIENT : ""

    BOUTIQUE ||--o{ VENTE : ""
    VENTE ||--|{ LIGNE_VENTE : contient
    PRODUIT ||--o{ LIGNE_VENTE : ""
    VENTE ||--o{ REGLEMENT : "payée par"
    CLIENT |o--o{ VENTE : "à crédit"

    BOUTIQUE ||--o{ RECEPTION : ""
    FOURNISSEUR |o--o{ RECEPTION : livre
    RECEPTION ||--|{ LIGNE_RECEPTION : contient
    PRODUIT ||--o{ LIGNE_RECEPTION : ""

    PRODUIT ||--o{ MOUVEMENT_STOCK : ""
    PRODUIT ||--|| STOCK_PRODUIT : "quantité courante"
    BOUTIQUE ||--o{ INVENTAIRE : ""
    INVENTAIRE ||--|{ LIGNE_INVENTAIRE : compte

    BOUTIQUE ||--o{ DEPENSE : ""
    CLIENT ||--o{ REMBOURSEMENT : verse
    BOUTIQUE ||--o{ CLOTURE_CAISSE : ""

    BOUTIQUE ||--o{ JOURNAL_AUDIT : ""
    BOUTIQUE ||--o{ OPERATION_RECUE : ""
    BOUTIQUE ||--o{ CHANGEMENT : ""
    BOUTIQUE ||--o| ABONNEMENT : ""
```

## Comptes et boutiques (E1)

**Utilisateur** — personne physique, peut travailler dans plusieurs boutiques.

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID | serveur |
| telephone | texte, unique | format E.164 (+223…) ; identifiant de connexion |
| nom_complet | texte | |
| mot_de_passe | hash Argon2 | |
| est_verifie | booléen | SMS ou activation par l'admin (SP-10) |
| est_admin_plateforme | booléen | MFA obligatoire si vrai (SP-83) |

**Boutique**

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID | |
| nom, adresse, telephone | texte | |
| devise | texte | `XOF` (fixe au MVP) |
| fuseau | texte | `Africa/Bamako` |
| plafond_remise_pct | entier | défaut 0 ; au-delà, PIN gérant (SP-31) |
| statut | énum | `essai`, `active`, `suspendue` |
| fin_essai | date | SP-92 |

**Membre** — lien utilisateur ↔ boutique avec un rôle.

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID | |
| boutique_id, utilisateur_id | FK | unique ensemble |
| role | énum | `gerant`, `caissier`, `magasinier`, `comptable` |
| pin_hash | hash | facultatif, 4 chiffres (SP-14) |
| actif | booléen | désactivation (SP-15) |
| prefixe_recu | texte court | ex. `C2` ; voir numérotation des reçus |

**Appareil** — téléphone enregistré, nécessaire à la synchronisation et à la révocation.

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID | généré par l'app à l'installation |
| boutique_id, membre_id | FK | dernier membre connecté |
| modele, version_app | texte | |
| derniere_synchro | horodatage | affichée dans la console admin (SP-90) |
| revoque | booléen | force la déconnexion à la prochaine synchro |

## Catalogue (E2)

**Categorie** : `id`, `boutique_id`, `nom`, `ordre`, `archive`.

**Unite** : `id`, `boutique_id`, `code` (`piece`, `paquet`, `carton`, `sac`, `kg`, `litre` ou personnalisé),
`libelle`, `decimale` (booléen : autorise 0,5 kg).

**Produit**

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID client | |
| boutique_id, categorie_id, unite_id | FK | |
| nom | texte | |
| nom_recherche | texte | minuscules sans accents, indexé (SP-24) |
| code_barres | texte, facultatif | unique par boutique |
| prix_vente | entier FCFA | |
| prix_achat_moyen | entier FCFA | coût unitaire moyen pondéré, recalculé à chaque réception |
| seuil_minimum | quantité | alerte (SP-44) |
| photo | fichier, facultatif | |
| version, archive | | |

**StockProduit** — quantité courante, *cache* du journal de mouvements, mise à jour dans la même transaction.
`produit_id` (clé), `boutique_id`, `quantite`, `maj_le`. Recalculable à tout moment par
`SUM(mouvement.quantite)`.

**Fournisseur** : `id`, `boutique_id`, `nom`, `telephone`, `delai_livraison_jours` (SP-46), `archive`.

## Ventes (E3)

**Client** : `id`, `boutique_id`, `nom`, `telephone`, `plafond_credit` (facultatif), `solde_du` (cache :
ventes à crédit − remboursements), `version`, `archive`.

**Vente**

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID client | |
| boutique_id, cree_par, appareil_id | FK | |
| numero | texte | `C2-000153` : préfixe du membre + compteur local (unique par boutique) |
| occurred_at | horodatage | |
| client_id | FK, facultatif | obligatoire si une part est à crédit |
| total_brut | entier | somme des lignes |
| remise | entier | montant ; `remise_autorisee_par` si au-delà du plafond |
| total_net | entier | `total_brut − remise` |
| montant_credit | entier | part non payée → dette client |
| statut | énum | `validee`, `annulee` |
| annulee_par, motif_annulation, annulee_le | | SP-35 |

**LigneVente** : `id`, `vente_id`, `produit_id`, `libelle` (copie du nom à la date de vente), `quantite`,
`prix_unitaire` (copie), `cout_unitaire` (copie du prix d'achat moyen, pour la marge estimée), `total_ligne`.

**Reglement** : `id`, `vente_id`, `mode` (`especes`, `mobile_money_declare`, `autre`), `montant`,
`reference` (facultative, texte libre). Libellé « déclaré » dans toutes les interfaces.

Invariant : `total_net = SUM(reglement.montant) + montant_credit`.

## Stock (E4)

**MouvementStock** — journal, jamais modifié ni supprimé.

| Champ | Type | Note |
| --- | --- | --- |
| id | UUID client | |
| boutique_id, produit_id, cree_par, appareil_id | FK | |
| type | énum | `vente`, `annulation_vente`, `reception`, `ajustement`, `inventaire`, `stock_initial` |
| quantite | quantité signée | négative pour une sortie |
| motif | énum, facultatif | ajustement : `casse`, `peremption`, `vol`, `erreur`, `autre` |
| source_type, source_id | | ligne de vente, ligne de réception, ligne d'inventaire… |
| occurred_at | horodatage | |

**Reception** : `id`, `boutique_id`, `fournisseur_id` (facultatif), `occurred_at`, `cree_par`, `total`.
**LigneReception** : `id`, `reception_id`, `produit_id`, `quantite`, `prix_achat_unitaire`.

**Inventaire** : `id`, `boutique_id`, `statut` (`en_cours`, `valide`, `abandonne`), `ouvert_par`,
`valide_par`, `ouvert_le`, `valide_le`, `categories` (périmètre).
**LigneInventaire** : `id`, `inventaire_id`, `produit_id`, `quantite_theorique` (au moment du comptage),
`quantite_comptee`, `ecart`, `ecart_valeur` (FCFA, au prix d'achat moyen).

À la validation, chaque écart non nul crée un `MouvementStock` de type `inventaire`. Les mouvements arrivés
pendant le comptage restent valables : l'écart est calculé sur la quantité théorique **au moment du comptage**
de la ligne, pas à la validation.

## Finance simplifiée (E5)

**Depense** : `id`, `boutique_id`, `categorie` (`loyer`, `transport`, `electricite`, `salaire`, `autre`…),
`montant`, `occurred_at`, `note`, `cree_par`, `version`, `annulee`.

**Remboursement** : `id`, `boutique_id`, `client_id`, `montant`, `mode`, `occurred_at`, `cree_par`.

**ClotureCaisse** (SP-53) : `id`, `boutique_id`, `jour` (date locale), `ventes_comptant`,
`remboursements_recus`, `depenses`, `solde_theorique`, `montant_compte`, `ecart`, `note`,
`cloturee_par`, `appareil_id`, `occurred_at`, `version`. Une clôture par jour et par boutique ; une nouvelle clôture du même jour remplace la
précédente et l'ancienne est conservée dans l'audit.

## Audit, synchronisation, plateforme (E6, E8, E9, E10)

**JournalAudit** : `id`, `boutique_id`, `membre_id`, `appareil_id`, `action` (`vente.annulee`,
`produit.prix_modifie`, `stock.ajuste`, `membre.role_modifie`…), `objet_type`, `objet_id`, `avant` (JSON),
`apres` (JSON), `occurred_at`, `received_at`. Aucune route de modification ou de suppression.

**OperationRecue** : `id` (= UUID de l'opération envoyée par l'appareil, clé primaire → idempotence),
`boutique_id`, `appareil_id`, `type`, `statut` (`appliquee`, `rejetee`), `erreur`, `received_at`.

**Changement** : journal servant au *pull*. `seq` (BIGSERIAL, curseur), `boutique_id`, `entite`,
`entite_id`, `operation` (`upsert`, `archive`), `version`, `cree_le`. Une ligne par entité modifiée.

**Abonnement** : `boutique_id` (clé, une ligne par boutique), `formule`, `statut` (`essai`, `payant`,
`expire`), `fin` (échéance du payant), `note`, `rappel_essai_pour` (fin d'essai déjà rappelée),
`modifie_par`, `modifie_le` — saisi à la main au MVP (SP-92). La fin d'essai reste sur la boutique
(`Boutique.fin_essai`).

**EvenementUsage** (SP-100) : compteur journalier, unique par (`boutique_id`, `jour`, `type`) ;
`type` parmi `synchro`, `operations`, `ventes`, `rejets` ; `valeur` incrémentée à chaque `/sync/push`.
`boutique_id` est remplacé par un pseudonyme HMAC dans les exports. Aucun contenu de vente, aucun nom
de client.

## Règles de calcul

| Calcul | Formule |
| --- | --- |
| Quantité en stock | `SUM(MouvementStock.quantite)` par produit |
| Prix d'achat moyen après réception | `(stock_avant × pam_avant + qté_reçue × prix_reçu) / (stock_avant + qté_reçue)`, arrondi au franc ; si `stock_avant ≤ 0`, `pam = prix_reçu` |
| Valeur du stock | `Σ max(quantité, 0) × prix_achat_moyen` |
| Bénéfice estimé d'une période | `Σ (prix_unitaire − cout_unitaire) × quantité` des ventes validées − remises − dépenses |
| Solde client | `Σ vente.montant_credit` (ventes validées) − `Σ remboursement.montant` |
| Solde théorique de caisse | ventes réglées en espèces + remboursements en espèces − dépenses du jour |

Toutes ces valeurs sont affichées avec la mention « estimation de gestion, pas une comptabilité certifiée »
(SP-54).
