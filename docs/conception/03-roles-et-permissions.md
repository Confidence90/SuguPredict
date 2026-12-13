# 03 — Rôles et permissions

Statut : proposition · Stories SP-12, SP-13, SP-14, SP-31, SP-35, SP-83.

Les permissions sont vérifiées **côté API** (source de vérité) et **côté application** (pour masquer les
actions interdites). Une opération synchronisée dont l'auteur n'a pas le droit est rejetée par le serveur
avec le motif `permission_refusee`, même si l'application l'a laissée passer.

## Matrice des droits

`✔` autorisé · `—` interdit · `PIN G` autorisé avec le PIN du gérant saisi sur place.

| Action | Gérant | Caissier | Magasinier | Comptable |
| --- | :---: | :---: | :---: | :---: |
| Modifier la boutique, le plafond de remise | ✔ | — | — | — |
| Ajouter, modifier, désactiver un employé | ✔ | — | — | — |
| Créer ou modifier un produit, une catégorie, une unité | ✔ | — | — | — |
| Changer un prix de vente | ✔ | — | — | — |
| Consulter le catalogue et le stock | ✔ | ✔ | ✔ | ✔ |
| Enregistrer une vente comptant | ✔ | ✔ | — | — |
| Remise jusqu'au plafond | ✔ | ✔ | — | — |
| Remise au-delà du plafond | ✔ | PIN G | — | — |
| Vente à crédit, créer un client | ✔ | ✔ | — | — |
| Annuler une vente | ✔ | — | — | — |
| Enregistrer un remboursement client | ✔ | ✔ | — | — |
| Réception fournisseur | ✔ | — | ✔ | — |
| Ajustement de stock | ✔ | — | ✔ | — |
| Ouvrir et compter un inventaire | ✔ | — | ✔ | — |
| Valider un inventaire | ✔ | — | — | — |
| Gérer les fournisseurs | ✔ | — | ✔ | — |
| Saisir une dépense | ✔ | — | — | — |
| Clôture de caisse journalière | ✔ | ✔ | — | — |
| Tableau de bord, rapports | ✔ | — | — | ✔ |
| Exports CSV / PDF | ✔ | — | — | ✔ |
| Journal d'audit | ✔ | — | — | ✔ |

L'**admin plateforme** n'appartient à aucune boutique : il agit depuis la console d'administration
(SP-90 à SP-92), avec MFA, et chacune de ses actions est inscrite au journal d'audit de la boutique concernée.

## Mise en œuvre

- Backend : une permission DRF `APermission("ventes.annuler")` lit le rôle du membre courant (déduit du jeton)
  dans une table de correspondance unique `PERMISSIONS_PAR_ROLE` (fichier `boutiques/permissions.py`).
- Mobile : la même table est fournie par l'API au démarrage (`GET /api/v1/moi`) et stockée localement ; les
  boutons interdits ne sont pas affichés.
- Tests : un test paramétré parcourt toute la matrice (rôle × action) et vérifie la réponse 2xx ou 403
  (critère de SP-13).

## Code PIN

- Le PIN sert à **changer rapidement d'utilisateur** sur un téléphone partagé et à autoriser une remise
  exceptionnelle ; il ne remplace pas le mot de passe à la première connexion.
- Il est haché côté serveur en PBKDF2-SHA256 (20 000 itérations, format Django), et non en Argon2 comme
  prévu au départ : c'est le seul format que le téléphone sait aussi vérifier, sans bibliothèque native.
- Seule l'empreinte du PIN des **gérants actifs** descend sur les appareils (pull, entité `membre`), pour
  autoriser une remise hors plafond sans réseau. Un PIN de 4 chiffres reste devinable par force brute à
  partir de l'empreinte : c'est une barrière au comptoir, pas un secret fort. Chaque remise hors plafond
  est notée au journal d'audit avec le gérant qui l'a autorisée (`vente.remise_hors_plafond`).
- 5 essais ratés bloquent le PIN sur l'appareil ; le gérant le débloque.
- Verrouillage automatique de la caisse après une inactivité réglable (défaut : 5 minutes).

## Double authentification des admins plateforme (SP-83)

- Obligatoire pour tout compte `est_admin_plateforme` ou `is_staff`, sur l'API comme sur l'administration
  Django : code TOTP à 6 chiffres (RFC 6238), compatible avec les applications d'authentification usuelles.
- Première fois : `POST /auth/mfa/configuration` avec téléphone et mot de passe renvoie le secret à scanner ;
  la première connexion réussie avec un code active la double authentification, et le secret n'est plus
  jamais renvoyé. Un code déjà utilisé est refusé (rejeu).
- Téléphone perdu : réinitialisation manuelle par un autre admin (vider `mfa_secret`), notée au journal.

## Désactivation d'un employé

1. Le gérant désactive le membre (en ligne ou hors ligne).
2. Le serveur marque le membre inactif et révoque ses jetons de rafraîchissement.
3. À la synchronisation suivante, chaque appareil reçoit le changement et ferme la session de ce membre.
4. Les opérations faites par ce membre **avant** la désactivation et encore en file d'attente sont acceptées
   (leur `occurred_at` est antérieur) ; celles faites après sont rejetées et signalées au gérant.
