# 05 — Contrat d'API (v1)

Statut : proposition · La référence finale sera le schéma OpenAPI généré par drf-spectacular (SP-03),
publié sur `/api/v1/schema/` et `/api/v1/docs/` en préprod.

## Conventions

| Sujet | Règle |
| --- | --- |
| Base | `https://<hôte>/api/v1/` ; HTTPS uniquement |
| Format | JSON, UTF-8 ; dates ISO 8601 en UTC (`2027-02-03T10:41:07Z`) |
| Montants | entiers FCFA (`1200`) ; quantités en chaîne décimale (`"2.500"`) pour éviter les arrondis |
| Authentification | `Authorization: Bearer <jeton d'accès>` (JWT, 15 min) ; jeton de rafraîchissement 30 jours, révocable |
| Boutique courante | Contenue dans le jeton (`boutique_id`, `membre_id`, `role`) ; jamais lue dans l'URL ou le corps |
| Pagination | `?page=` et `?taille=` (max 200) ; réponse `{ "resultats": [...], "suivant": …, "total": … }` |
| Erreurs | `{ "code": "permission_refusee", "message": "…", "champs": {…} }` avec 400, 401, 403, 404, 409 ou 422 |
| Idempotence hors sync | En-tête `Idempotency-Key` accepté sur les POST de création de la console web |
| Limitation | Connexion : 5 essais / 15 min par numéro et par IP (SP-82) |

## Comptes et session (E1)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| POST | `/auth/inscription` | public | SP-10 |
| POST | `/auth/verification` | public (code SMS) | SP-10 |
| POST | `/auth/connexion` | public → renvoie les boutiques de l'utilisateur ; admins plateforme : `code_mfa` obligatoire (`mfa_a_configurer` 403, `mfa_requis` 401) | SP-10, SP-83 |
| POST | `/auth/mfa/configuration` | admin plateforme (téléphone + mot de passe) → secret TOTP et URI `otpauth://` ; refusé une fois la double authentification active | SP-83 |
| POST | `/auth/boutique` | utilisateur → choisit la boutique, reçoit les jetons | SP-12 |
| POST | `/auth/rafraichir` | utilisateur | — |
| POST | `/auth/deconnexion` | utilisateur → révoque le jeton de rafraîchissement | SP-15 |
| POST | `/auth/mot-de-passe` | utilisateur → remplace un mot de passe provisoire donné par le gérant | SP-12 |
| GET | `/moi` | membre → profil, rôle, permissions, boutique, `pin_defini`, `dernier_numero_recu` | SP-13 |
| POST | `/moi/pin` | membre → définit son code PIN à 4 chiffres (refuse 0000, 1234…) | SP-14 |
| POST | `/appareils` | membre → enregistre l'appareil | SP-61 |
| POST | `/boutiques` | utilisateur vérifié → crée une boutique et devient gérant | SP-11 |
| PATCH | `/boutique` | gérant | SP-11, SP-31 |
| GET, POST | `/membres` | gérant | SP-12 |
| PATCH | `/membres/{id}` | gérant (rôle, actif, PIN) | SP-12, SP-14, SP-15 |

## Catalogue (E2)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| GET, POST | `/categories` | lecture : tous ; écriture : gérant | SP-20 |
| GET, POST | `/unites` | idem | SP-20 |
| GET, POST | `/produits` | idem ; `?q=` recherche, `?categorie=`, `?sous_seuil=1`, `?archives=1` ; `id` et `stock_initial` facultatifs à la création | SP-21, SP-24, SP-44 |
| GET, PATCH | `/produits/{id}` | idem ; changement de prix → audit ; `archive: true` retire le produit ; `version_base` signale un conflit | SP-22 |
| POST | `/produits/import` | `catalogue.modifier` ; formulaire `fichier` (CSV, 1 Mo, 2 000 lignes) ; `?essai=1` vérifie sans rien garder → `importes`, `erreurs[{ligne, nom, motif}]`, `categories_creees` | SP-23 |
| GET | `/produits/import/modele.csv` | idem → modèle à remplir | SP-23 |
| GET, POST, PATCH | `/fournisseurs` | gérant, magasinier | SP-46 |

## Ventes, clients, finance (E3, E5)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| GET | `/ventes` | gérant, comptable : toutes ; caissier : les siennes. Filtres `du`, `au` (AAAA-MM-JJ), `caissier`, `statut` | SP-35, SP-71 |
| GET | `/ventes/{id}` | gérant, comptable, auteur | SP-34 |
| GET | `/ventes/{id}/recu.pdf` | non livré : le reçu PDF est produit sur le téléphone, même hors ligne | SP-34 |
| POST | `/ventes/{id}/annulation` | gérant ; corps `{ "motif": "…" }` | SP-35 |
| GET, POST, PATCH | `/clients` | gérant, caissier ; `?debiteurs=1` trie par solde, `&tri=anciennete` par `dette_depuis` | SP-33, SP-51 |
| GET | `/remboursements?client=` | gérant, caissier (saisie : `remboursement.enregistrer`) | SP-52 |
| GET | `/depenses?du=&au=&archives=1` | gérant (saisie et modification : `depense.enregistrer`) | SP-50 |
| GET | `/caisse/{jour}` | gérant, caissier → calcul du jour | SP-53 |
| POST | `/caisse/{jour}/cloture` | gérant, caissier ; corps `{ "montant_compte": 152000, "note": "…" }` ; refaire la clôture la remplace (audit `caisse.cloture_remplacee`) ; jour futur refusé | SP-53 |

La création d'une vente, d'une réception, d'un ajustement ou d'une dépense **depuis le téléphone** passe par
`/sync/push`, pas par ces routes : voir [04 — Synchronisation](04-synchronisation.md).

## Stock (E4)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| GET | `/stock` | tous ; quantité, sous le seuil en premier, quantité à commander, valeur au CUMP totale et par catégorie | SP-44, SP-45 |
| GET | `/produits/{id}/mouvements` | gérant, magasinier, comptable | SP-43 |
| GET | `/receptions` | gérant, magasinier | SP-40 |
| GET | `/inventaires` | gérant, magasinier (comptage : `inventaire.compter`) | SP-42 |
| GET | `/inventaires/{id}` | idem ; lignes, écarts en quantité et en FCFA | SP-42 |
| POST | `/inventaires/{id}/validation` | gérant | SP-42 |

## Synchronisation (E6)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| POST | `/sync/push` | membre actif | SP-61, SP-62 |
| GET | `/sync/pull?depuis=&limite=` | membre actif | SP-60, SP-62 |
| GET | `/sync/rejets` | gérant → opérations rejetées à vérifier | SP-64 |

Types d'opération acceptés par `/sync/push` à la fin du sprint 4 :

| Type | Payload | Droit |
| --- | --- | --- |
| `vente.enregistrer` | `vente_id`, `numero`, `client_id?`, `lignes[]`, `remise`, `remise_autorisee_par?`, `reglements[]` (vide si tout à crédit), `montant_credit` | `ventes.enregistrer` ; + `ventes.credit` si crédit ; + `ventes.remise` si remise ; hors plafond : gérant actif dans `remise_autorisee_par` |
| `vente.annuler` | `vente_id`, `motif` (3 caractères au moins) | `ventes.annuler` |
| `reception.enregistrer` | `reception_id`, `fournisseur_id?`, `lignes[]` (`ligne_id`, `produit_id`, `quantite`, `prix_achat_unitaire`) | `receptions.enregistrer` |
| `client.enregistrer` | `id`, `nom`, `telephone?`, `plafond_credit?`, `archive?`, `version_base?` | `ventes.credit` |
| `stock.ajuster` | `ajustement_id`, `produit_id`, `quantite` (signée), `motif` (casse, peremption, vol, erreur, autre), `note` (obligatoire pour « autre ») | `stock.ajuster` |
| `inventaire.compter` | `inventaire_id`, `categories[]` (à l'ouverture), `lignes[]` (`produit_id`, `quantite_comptee`) ; le comptage le plus récent d'un produit l'emporte ; refusé (`inventaire_valide`) après validation | `inventaires.compter` |
| `inventaire.valider` | `inventaire_id` ; écarts mesurés au stock du moment de la validation ; produits non comptés inchangés | `inventaires.valider` |
| `remboursement.enregistrer` | `remboursement_id`, `client_id`, `montant`, `mode` ; un solde négatif est accepté et signalé (`client.solde_negatif`) | `remboursements.enregistrer` |
| `depense.enregistrer` | `id`, `categorie`, `montant`, `date`, `note`, `archive` ; modification partielle permise, tracée avant / après | `depenses.enregistrer` |
| `fournisseur.enregistrer` | `id`, `nom`, `telephone?`, `delai_livraison_jours?`, `archive?`, `version_base?` | `fournisseurs.gerer` |
| `produit.enregistrer` | `id`, champs de `/produits` (création : `nom`, `unite`, `prix_vente`, `stock_initial?` ; modification : champs changés seulement), `version_base?` ; un prix changé demande `prix.modifier` et va au journal | `catalogue.modifier` |
| `categorie.enregistrer` · `unite.enregistrer` | champs de `/categories` · `/unites` avec `id` | `catalogue.modifier` |
| `caisse.cloturer` | `jour`, `montant_compte`, `note?` ; le solde théorique est calculé par le serveur à la réception | `produit.enregistrer` | `id`, champs de `/produits` (création : `nom`, `unite`, `prix_vente`, `stock_initial?` ; modification : champs changés seulement), `version_base?` ; un prix changé demande `prix.modifier` et va au journal | `catalogue.modifier` |
| `categorie.enregistrer` · `unite.enregistrer` | champs de `/categories` · `/unites` avec `id` | `catalogue.modifier` |
| `caisse.cloturer` |

Les clés de payload commençant par `_` sont réservées au téléphone et ne sont jamais envoyées.

Le pull renvoie, dans l'ordre : `membre`, `unite`, `categorie`, `fournisseur`, `client`, `produit`, `stock`.

## Rapports et audit (E7, E8)

| Méthode | Route | Rôle | Story |
| --- | --- | --- | --- |
| GET | `/rapports/tableau-de-bord?jour=` | gérant, comptable | SP-70 |
| GET | `/rapports/ventes?du=&au=&pas=jour\|semaine\|mois` | gérant, comptable | SP-71 |
| GET | `/rapports/top-produits?du=&au=` | gérant, comptable | SP-71 |
| GET | `/rapports/marges?du=&au=` | gérant, comptable — P1 | SP-72 |
| GET | `/rapports/reapprovisionnement?couverture=7` | `rapports.consulter` ou `receptions.enregistrer` ; couverture de 1 à 60 jours | sprint 6 |
| GET | `/exports/{ventes\|stock\|depenses}.{csv\|pdf}?du=&au=` | gérant, comptable | SP-73 |
| GET | `/audit?membre=&action=&objet=&du=&au=` | gérant, comptable ; `action` exacte ou préfixe terminé par « . » (`vente.`) ; paginé | SP-81 |
| GET | `/audit/actions` · `/audit/membres` | gérant, comptable → valeurs des filtres de la console | SP-81 |

Exports : CSV séparé par « ; » avec BOM (ouverture directe dans Excel), dernière ligne = avertissement ;
PDF A4 avec l'avertissement en pied. Chaque export est inscrit au journal (`export.genere`).

Import CSV : colonnes `nom;categorie;unite;prix_vente;prix_achat;stock_initial;seuil_minimum;code_barres`
(`nom`, `unite`, `prix_vente` obligatoires), séparateur « ; », « , » ou tabulation, UTF-8 ou
Windows-1252 (Excel), virgule décimale acceptée. L'unité se cherche par code ou libellé ; une
catégorie inconnue est créée. Chaque ligne est appliquée seule : une ligne fausse est listée, les
autres passent. Un import réel est inscrit au journal (`catalogue.importe`).

Réapprovisionnement (première version, avant la prévision « IA » prévue après le pilote) : demande
par jour = 0,6 × moyenne des 7 derniers jours + 0,4 × moyenne des 28 derniers jours (ventes
annulées exclues, produit récent : moyenne sur son âge) ; délai = délai du fournisseur de la
dernière réception, 3 jours sinon ; à commander = demande × (délai + couverture) − stock, arrondi à
l'unité entière au-dessus si l'unité ne se fractionne pas. Statut `rupture`, `urgent` (stock épuisé
avant la livraison), `a_prevoir` ou `suffisant` ; `confiance: faible` sous 7 jours de ventes.

Chaque réponse de rapport porte `"avertissement": "Estimation de gestion, pas une comptabilité certifiée."`
(SP-54).

## Administration plateforme (E9, E10)

Préfixe `/plateforme/`, réservé aux admins plateforme avec MFA active (`GET /moi` côté utilisateur
expose `est_admin_plateforme`). Chaque action est inscrite au journal de la boutique concernée.

| Méthode | Route | Story |
| --- | --- | --- |
| GET | `/plateforme/boutiques?q=&statut=` (statut, membres, dernière synchro, ventes 7 j, `derniere_vente`, `jours_sans_vente`, essais finissant sous 7 j, `a_relancer` : boutiques actives ou en essai sans vente depuis 3 jours) | SP-90 |
| GET | `/plateforme/boutiques/{id}` (+ membres et téléphones) | SP-90 |
| POST | `/plateforme/boutiques/{id}/suspension` (`motif` obligatoire) · `/reactivation` | SP-91 |
| POST | `/plateforme/boutiques/{id}/reinitialisation-gerant` → mot de passe provisoire, sessions du gérant révoquées | SP-91 |
| PATCH | `/plateforme/boutiques/{id}/abonnement` (`fin_essai`, `statut`, `formule`, `fin`, `note`) | SP-92 |
| GET | `/plateforme/comptes-en-attente` · POST `/plateforme/comptes/{id}/activation` | activation manuelle du pilote |
| GET | `/plateforme/indicateurs` (activation, jours actifs, rétention 30 j) | SP-100 |
| GET | `/plateforme/evenements.csv` (compteurs journaliers, boutique pseudonyme) | SP-100 |

Rappel de fin d'essai (J-7, une fois par date de fin) : commande quotidienne
`python manage.py rappels_fin_essai`.
