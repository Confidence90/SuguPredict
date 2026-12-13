# SuguPredict — application mobile

Application Android (Flutter) des commerçants : caisse, stock, dettes, dépenses. Conçue hors ligne
d'abord pour des téléphones d'entrée de gamme ; appareil de référence : **Infinix Note 11**.

## Lancer

```bash
flutter pub get
# Émulateur Android, API locale sur la machine hôte (http://10.0.2.2:8000/api/v1 par défaut) :
flutter run
# Téléphone réel ou préprod :
flutter run --dart-define=API_URL=https://<hôte>/api/v1
```

## Code généré

La base locale utilise Drift ; le fichier `lib/data/local/base_locale.g.dart` est versionné.
Après une modification des tables :

```bash
dart run build_runner build
```

La CI échoue si le fichier généré n'est pas à jour.

## Vérifier

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Test de contrat contre un vrai backend (ignoré par défaut) : voir l'en-tête de
`test/contrat_api_test.dart`.

## Organisation

```
lib/
├── app/        Thème, routes (go_router) et règles de navigation par rôle
├── core/       Configuration, formats FCFA / dates / téléphone, erreurs, widgets communs
├── data/       Client HTTP (renouvellement des jetons), appels API, stockage sécurisé,
│               base locale Drift, synchronisation, encaissement
├── domain/     Modèles, état de session, codes de permission
├── state/      Providers Riverpod, gestion de la session
└── features/   Écrans : démarrage, connexion, inscription, boutique, accueil, employés,
                catalogue, caisse, reçu, ventes, réception, code PIN
```

## Livré au sprint 1

| Écran | Stories |
| --- | --- |
| Connexion, inscription, attente d'activation (pilote), vérification par code | SP-10 |
| Choix et création de la boutique | SP-11 |
| Changement obligatoire du mot de passe provisoire | SP-12 |
| Accueil : seuls les modules autorisés pour le rôle sont affichés | SP-13 |
| Employés : liste, ajout avec rôle, désactivation | SP-12, SP-15 |

Démarrage sans réseau : le dernier profil connu est conservé sur le téléphone et la boutique
s'ouvre avec un bandeau « Hors ligne ».

## Livré au sprint 2

| Écran ou service | Stories |
| --- | --- |
| Base locale (Drift) : catalogue, stock, file d'opérations ; synchronisation à l'ouverture et en tirant l'accueil | SP-60 |
| Catalogue du gérant : recherche, fiche produit (stock initial, seuil, code-barres), archivage | SP-21, SP-22 |
| Catégories et unités, unités personnalisées | SP-20 |
| Caisse : recherche locale dès 2 lettres, sans réseau | SP-24 |
| Panier : ajout, quantités (au poids pour kg et litre), retrait, total | SP-30 |
| Encaissement : espèces avec monnaie à rendre, mobile money et autre « déclarés » | SP-32 |
| Code PIN facultatif, verrouillage après un délai réglable, 5 essais ratés ferment la session | SP-14 |

La vente est écrite sur le téléphone **avant** l'envoi : dans une même transaction, la vente part
dans la file d'opérations, le stock local baisse et le compteur des reçus avance. Elle est ensuite
envoyée tout de suite à `/sync/push`. Sans réseau, elle reste dans la file et repart à la
synchronisation suivante, sans doublon possible (identifiant d'opération unique).

## Livré au sprint 3

| Écran ou service | Stories |
| --- | --- |
| Remise à l'encaissement ; au-delà du plafond de la boutique, le gérant tape son PIN sur le téléphone du caissier (vérifié sans réseau) | SP-31 |
| Vente à crédit : choix ou création du client, acompte, alerte si le plafond de crédit est dépassé | SP-33 |
| Reçu partageable en texte (SMS, WhatsApp) ou en PDF format ticket, depuis la confirmation et l'historique | SP-34 |
| Ventes du jour : ventes du téléphone en attente puis ventes du serveur ; détail ; annulation par le gérant avec motif | SP-35 |
| Réception de marchandises : fournisseur (création sur place), produits, quantités, prix d'achat | SP-40, SP-46 |
| Synchronisation automatique : après chaque opération, au retour dans l'application, toutes les 10 min ; réessais à 5 s, 30 s, 2 min puis 10 min ; heure de la dernière synchronisation conservée | SP-61, SP-62 |

Toutes les opérations (client, fournisseur, réception, annulation) suivent la même règle que la
vente : écrites d'abord sur le téléphone, puis envoyées. Au pull, le stock et la dette des clients
reçus du serveur sont corrigés des opérations encore en attente, pour que l'affichage reste juste.

Les limites notées à ce sprint sont levées depuis (voir « Après le sprint 5 »).

## Livré au sprint 4

| Écran ou service | Stories |
| --- | --- |
| Stock : produits sous le seuil en premier avec la quantité à commander, valeur au prix d'achat moyen, totale et par catégorie (calculée sur le téléphone) | SP-44, SP-45 |
| Fiche stock d'un produit : ajustement avec motif (casse, péremption, vol, erreur, autre) et historique des mouvements (en ligne) | SP-41, SP-43 |
| Inventaire guidé : choix des rayons, comptage gardé sur le téléphone (reprise), écarts estimés en quantité et en FCFA ; le gérant valide sur place, ou plus tard les comptages reçus d'autres téléphones | SP-42 |
| Dettes clients : par montant ou par ancienneté, fiche client, remboursement avec reçu texte partageable | SP-51, SP-52 |
| Dépenses du mois : ajout, modification, suppression (gérant), visibles hors ligne tant qu'elles attendent l'envoi | SP-50 |
| Opérations à vérifier : refus du serveur avec motif et auteur (boutique entière en ligne, ce téléphone hors ligne) | SP-64 |
| Indicateur de synchronisation : hors ligne, opérations en attente, dernière synchronisation réussie avec la date si elle n'est pas du jour | SP-64 |

Les providers en erreur ne sont plus réessayés automatiquement : hors ligne, l'écran l'indique
tout de suite et la synchronisation garde ses propres réessais.

## Livré au sprint 5

| Écran ou service | Stories |
| --- | --- |
| Clôture de caisse : solde théorique du jour (ventes comptant + remboursements − dépenses), montant compté, écart affiché avant validation ; une nouvelle clôture du jour remplace la précédente | SP-53 |
| Carte « Aujourd'hui » sur l'accueil (gérant) et tableau de bord : jour comparé à la veille, 7 derniers jours, meilleures ventes, produits à commander | SP-70 |
| Mention « estimation » sur les chiffres de bénéfice et de marge | SP-54 |
| Assistant « Premiers pas » : produits, première vente, premier employé ; disparaît une fois fait ou masqué | SP-101 |
| Aide : questions fréquentes et bouton WhatsApp vers le support, avec l'identifiant de la boutique | SP-102 |

La clôture et le tableau de bord demandent le réseau : le calcul se fait sur le serveur, qui voit les
ventes de tous les téléphones. Hors ligne, la carte « Aujourd'hui » l'indique.

Numéro du support (sans « + ») à fixer à la construction :

```bash
flutter build apk --release --dart-define=API_URL=https://<hôte>/api/v1
```

Le support SuguPredict (+223 90 11 70 51) est le numéro par défaut ;
`--dart-define=SUPPORT_WHATSAPP=223XXXXXXXX` le remplace.

## Après le sprint 5 : limites levées

| Avant | Maintenant |
| --- | --- |
| Une annulation en attente ne rétablissait le stock qu'au pull suivant l'envoi | Le stock et la dette du client sont rétablis tout de suite ; l'effet est gardé dans l'opération (clé `_local`, jamais envoyée) et reste juste à chaque pull |
| Le catalogue (produits, catégories, unités) ne se modifiait qu'avec du réseau | Opérations `produit.enregistrer`, `categorie.enregistrer`, `unite.enregistrer` : appliquées sur le téléphone puis envoyées ; seuls les champs modifiés partent |
| Rien ne partait application fermée | WorkManager : tâche Android toutes les 15 min environ quand le réseau est là (`lib/data/synchro/arriere_plan.dart`) ; un envoi en double avec l'application ouverte est sans danger (identifiant d'opération) |

Une opération **refusée** par le serveur voit désormais son effet retiré du téléphone (stock,
dette, produit créé ou modifié), une seule fois même si l'application et la tâche de fond
reçoivent le refus.

## Livré au sprint 6

| Écran ou service | Stories |
| --- | --- |
| Scan du code-barres à la caméra (`mobile_scanner`, EAN-13/8, UPC, Code 128/39) : à la caisse le produit va au panier, dans la fiche produit le champ est rempli et un code déjà pris est signalé | SP-25 |
| « À commander » : prévision de réapprovisionnement pour 7, 14 ou 30 jours, lue sur le serveur (gérant, magasinier, comptable) | sprint 6 |

Le scan marche hors ligne (recherche du code dans la base du téléphone). La caméra est demandée à la
première utilisation ; refusée, le code se tape à la main. La prévision demande le réseau.
Dans les tests, `lecteurCodeBarresProvider` remplace la caméra.

### Impression Bluetooth du reçu (SP-36)

Imprimante de référence : **Zjiang ZJ-5802LD**, 58 mm, Bluetooth classique, commandes ESC/POS.

- `lib/domain/ticket_escpos.dart` construit le ticket : 32 colonnes, nom de la boutique en double
  largeur, total en double hauteur, texte en ASCII (accents retirés, la table de caractères de ces
  imprimantes variant selon les lots), pas de commande de coupe (pas de massicot).
- `lib/data/impression/imprimante.dart` : liaison par `print_bluetooth_thermal` (imprimantes
  appairées seulement, connexion gardée entre deux reçus) ; l'imprimante choisie est rangée dans
  la table `meta` du téléphone. `liaisonImprimanteProvider` est remplacé dans les tests.
- Bouton **Imprimer** sous les boutons de partage (vente terminée, détail d'une vente) ; page
  d'essai depuis le choix de l'imprimante.

À vérifier sur l'imprimante réelle : alignement des colonnes, lisibilité du total en double
hauteur, et si l'on veut les accents, la table de caractères qu'elle accepte (PC850 ou
Windows-1252).
