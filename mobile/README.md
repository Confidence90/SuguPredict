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
                catalogue, caisse, code PIN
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

Reste pour le sprint 3 : réessais automatiques avec délai croissant, envoi en arrière-plan,
modification du catalogue hors ligne, reçu partageable, vente à crédit et remise.
