# 06 — Écrans et parcours

Statut : inventaire pour le designer UX/UI (sprint 0) · Les maquettes valident ces écrans avant chaque sprint
(Definition of Ready).

## Principes d'interface

- Conçu pour un Android d'entrée de gamme (écran 5,5 à 6,5 pouces, 2 à 3 Go de RAM) et une lumière forte.
- Boutons d'au moins 48 dp ; gros chiffres pour les montants ; montants toujours suivis de « FCFA ».
- Une vente en 3 gestes minimum : chercher ou toucher le produit, ajuster la quantité, encaisser.
- Libellés courts en français simple ; pictogrammes doublés d'un texte.
- Aucun écran de caisse n'attend le réseau ; le bandeau de synchronisation est toujours visible.
- Formats : `12 500 FCFA`, `03/02/2027 10:41`, fuseau Africa/Bamako.

## Navigation mobile par rôle

```mermaid
flowchart TD
    L["Connexion / PIN"] --> R{Rôle}
    R -->|Gérant| G["Accueil gérant<br/>tableau de bord du jour"]
    R -->|Caissier| C["Caisse"]
    R -->|Magasinier| M["Stock"]
    R -->|Comptable| K["Console web uniquement<br/>(rapports, exports)"]

    G --> C
    G --> M
    G --> D["Dettes clients"]
    G --> F["Dépenses"]
    G --> P["Catalogue"]
    G --> E["Employés"]
    G --> V["Opérations à vérifier"]

    C --> CP["Panier"] --> CE["Encaissement"] --> CR["Reçu"]
    C --> D
    C --> CC["Clôture de caisse"]

    M --> MR["Réception fournisseur"]
    M --> MA["Ajustement"]
    M --> MI["Inventaire guidé"]
    M --> MH["Historique produit"]
```

## Inventaire des écrans mobiles

| N° | Écran | Rôles | Contenu essentiel | Stories | Sprint |
| --- | --- | --- | --- | --- | --- |
| M01 | Inscription, vérification | Gérant | Téléphone, mot de passe, code SMS ou « en attente d'activation » | SP-10 | S1 |
| M02 | Connexion | Tous | Téléphone + mot de passe ; choix de la boutique si plusieurs | SP-10 | S1 |
| M03 | Assistant de démarrage | Gérant | Boutique → premier employé → 5 produits → vente test | SP-11, SP-101 | S1 / S5 |
| M04 | Verrouillage PIN, changement d'utilisateur | Tous | Liste des employés de l'appareil, clavier PIN | SP-14 | S2 |
| M05 | Accueil gérant | Gérant | Ventes du jour, bénéfice estimé, alertes stock, dettes totales, raccourcis | SP-70 | S5 |
| M06 | Caisse — recherche | Caissier, gérant | Champ de recherche, grille des produits fréquents, catégories | SP-24, SP-30 | S2 |
| M07 | Panier | Caissier, gérant | Lignes, quantités (+/−, saisie décimale), remise, total | SP-30, SP-31 | S2 / S3 |
| M08 | Encaissement | Caissier, gérant | Espèces (montant reçu → rendu), mobile money déclaré, autre ; part à crédit + client | SP-32, SP-33 | S2 / S3 |
| M09 | Reçu | Caissier, gérant | Aperçu, partage WhatsApp / SMS, impression Bluetooth 58 mm, nouvelle vente | SP-34, SP-36 | S3 / S6 |
| M10 | Historique des ventes | Gérant, caissier (les siennes) | Liste du jour ; détail ; bouton annuler (gérant) avec motif | SP-35 | S3 |
| M11 | Catalogue | Gérant | Liste, filtres, création et modification de produit, catégories, unités | SP-20 à SP-22 | S2 |
| M12 | Stock | Tous | Quantités, sous le seuil en premier, valeur du stock | SP-44, SP-45 | S4 |
| M13 | Réception fournisseur | Magasinier, gérant | Fournisseur, lignes produit / quantité / prix d'achat | SP-40, SP-46 | S3 |
| M14 | Ajustement | Magasinier, gérant | Produit, quantité +/−, motif obligatoire | SP-41 | S4 |
| M15 | Inventaire guidé | Magasinier, gérant | Choix des catégories, comptage produit par produit, reprise, écarts, validation gérant | SP-42 | S4 |
| M16 | Historique d'un produit | Magasinier, gérant | Mouvements datés avec auteur | SP-43 | S4 |
| M17 | Dettes clients | Gérant, caissier | Débiteurs triés, détail d'un client, remboursement | SP-51, SP-52 | S4 |
| M18 | Dépenses | Gérant | Liste du jour / du mois, ajout | SP-50 | S4 |
| M19 | Clôture de caisse | Gérant, caissier | Calcul du jour, montant compté, écart | SP-53 | S5 |
| M20 | Employés | Gérant | Liste, ajout, rôle, PIN, désactivation | SP-12, SP-15 | S1 / S2 |
| M21 | Opérations à vérifier | Gérant | Opérations rejetées par le serveur, motif, auteur | SP-64 | S4 |
| M22 | Aide | Tous | Bouton WhatsApp support (avec identifiant boutique), guide | SP-102 | S5 |
| M23 | Scan du code-barres | Caissier, gérant | Caméra depuis la caisse (ajout au panier) et la fiche produit (remplit le code) | SP-25 | S6 |
| M24 | À commander | Gérant, magasinier, comptable | Prévision pour 7, 14 ou 30 jours : statut, quantité conseillée, coût estimé, méthode | — | S6 |

## Écrans de la console web

| N° | Écran | Rôles | Stories | Sprint |
| --- | --- | --- | --- | --- |
| W01 | Connexion (+ MFA admin) | Tous | SP-10, SP-83 | S1 / S4 |
| W02 | Tableau de bord | Gérant, comptable | SP-70 | S5 |
| W03 | Ventes par période, top produits | Gérant, comptable | SP-71 | S5 |
| W04 | Exports CSV / PDF | Gérant, comptable | SP-73 | S5 |
| W05 | Journal d'audit | Gérant, comptable | SP-81 | S5 |
| W06 | Employés | Gérant | SP-12 | S1 |
| A01 | Boutiques (admin plateforme) | Admin | SP-90, SP-91 | S5 |
| A02 | Essais et abonnements | Admin | SP-92 | S5 |
| A03 | Indicateurs du pilote | Admin, PO | SP-100 | S5 |
| W07 | Import du catalogue (CSV) | Gérant | SP-23 | S6 |
| W08 | À commander | Gérant, comptable | — | S6 |

Livré au sprint 5 : la console (`admin-web/`) ajoute une rubrique **Marges** (SP-72), un écran de
changement du mot de passe provisoire et, dans l'espace plateforme, **Comptes à activer**
(activation manuelle du pilote). A01 et A02 sont réunis : la fiche d'une boutique porte la suspension,
la réinitialisation de l'accès du gérant et l'essai / abonnement. Sur le téléphone, le gérant a aussi
un tableau de bord (carte « Aujourd'hui » sur l'accueil et écran détaillé) et l'assistant
« Premiers pas » (SP-101).

Livré au sprint 6 : W07 (modèle à télécharger, vérification à blanc, puis import ; les lignes
refusées sont listées avec leur motif), W08 et M24 (prévision « À commander »), M23 (scan), et sur
A01 le bloc « À appeler » : boutiques sans vente depuis 3 jours, avec le gérant et son numéro.

## Parcours détaillé : vente à crédit hors ligne (démonstration du sprint 3)

1. Le caissier ouvre la caisse (M06) ; le bandeau indique « Hors ligne ».
2. Il cherche « riz », touche « Riz 25 kg », règle la quantité à 2 (M07).
3. Il touche « Encaisser » (M08), saisit 10 000 FCFA reçus en espèces sur 32 000, choisit le client
   « Awa Traoré » ; 22 000 FCFA passent à crédit.
4. L'application enregistre la vente, baisse le stock de 2 et ajoute l'opération à la file — en une transaction.
5. Le reçu C2-000153 s'affiche (M09) ; le caissier le partage par WhatsApp quand le réseau revient.
6. Au retour du réseau, la vente part au serveur ; le solde d'Awa Traoré et le stock se mettent à jour sur le
   téléphone du gérant au pull suivant.
