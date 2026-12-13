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
├── data/       Client HTTP (renouvellement des jetons), appels API, stockage sécurisé
├── domain/     Modèles, état de session, codes de permission
├── state/      Providers Riverpod, gestion de la session
└── features/   Écrans : démarrage, connexion, inscription, boutique, accueil, employés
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
