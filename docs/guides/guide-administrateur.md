# Guide de l'administrateur de la plateforme — SuguPredict

Pour l'équipe SuguPredict qui accompagne les boutiques du pilote. L'installation des serveurs est
décrite dans [exploitation.md](../exploitation.md).

## 1. Accès

- Le compte administrateur est créé par `python manage.py createsuperuser` (il est alors
  administrateur de la plateforme), ou en cochant **est admin plateforme** sur un utilisateur dans
  l'administration Django (`/admin/`).
- La **double authentification est obligatoire**. À la première connexion à la console, la clé
  s'affiche : ajoutez-la dans une application d'authentification (Google Authenticator, Aegis…),
  puis saisissez le code à 6 chiffres. Sans elle, l'espace plateforme est refusé.
- Console : après la connexion, bouton **Espace plateforme**.

## 2. Comptes à activer (pilote)

Sans fournisseur SMS (`SMS_BACKEND=aucun`), chaque nouveau gérant attend une activation.

1. Console → **Comptes à activer**.
2. Appelez le numéro affiché pour confirmer l'identité et le commerce.
3. Touchez **Activer**. La personne peut se connecter tout de suite.

## 3. Boutiques

Console → **Boutiques** : statut, gérant, nombre d'utilisateurs actifs, dernière synchronisation,
ventes des 7 derniers jours. Recherche par nom ou téléphone, filtre par statut. En haut, la liste
des essais qui se terminent dans 7 jours ou moins.

Le bloc **À appeler** liste les boutiques actives ou en essai qui n'ont enregistré **aucune vente
depuis 3 jours** (ou jamais), avec le gérant et son numéro. Appelez-les : c'est souvent un
téléphone en panne, un oubli de synchronisation ou une difficulté de prise en main. La colonne
« Synchro » indique aussi « N j sans vente ».

**Gérer** une boutique ouvre sa fiche :

| Action | Effet | Journal |
| --- | --- | --- |
| Suspendre (motif obligatoire) | Tous les membres sont refusés, même avec un jeton déjà ouvert. Les données sont gardées. | `plateforme.boutique_suspendue` |
| Réactiver | La boutique repasse « active » si l'abonnement est payant, sinon « essai » | `plateforme.boutique_reactivee` |
| Réinitialiser l'accès du gérant | Un mot de passe provisoire est affiché **une seule fois** ; les sessions ouvertes du gérant sont fermées ; il doit changer le mot de passe à la connexion | `plateforme.acces_gerant_reinitialise` |
| Essai et abonnement | Fin d'essai, statut (essai, payant, expiré), formule, échéance, note | `plateforme.abonnement_modifie` |

Dictez le mot de passe provisoire au gérant par téléphone ; ne l'envoyez pas par écrit.
Le paiement n'est pas géré dans l'application : l'abonnement est noté à la main après encaissement.

## 4. Rappel de fin d'essai

La commande suivante prévient chaque gérant dont l'essai finit dans 7 jours (une seule fois par
date de fin) :

```bash
python manage.py rappels_fin_essai
```

À lancer **une fois par jour** (cron ou tâche planifiée du serveur). Pendant le pilote, aucun SMS ne
part : avec `SMS_BACKEND=console` le message est écrit dans les journaux, avec `aucun` il n'est pas
envoyé du tout. L'équipe appelle alors le gérant à partir de la liste « Essais qui se terminent » de
la console.

## 5. Indicateurs du pilote

Console → **Indicateurs** :

- **Activation** : part des boutiques qui ont enregistré au moins une vente.
- **Jours actifs sur 30** : moyenne, par boutique, des jours où au moins une opération a été
  envoyée.
- **Rétention à 30 jours** : parmi les boutiques créées il y a 30 jours ou plus, part de celles
  actives dans les 7 derniers jours.
- Ventes et opérations refusées par jour, toutes boutiques.

Les chiffres viennent de **compteurs journaliers** par boutique (synchronisations, opérations,
ventes, refus) : aucun contenu de vente, prix ou nom de client n'est compté.
**Événements anonymisés (CSV)** exporte ces compteurs avec un identifiant de boutique pseudonyme
(stable, non réversible sans la clé du serveur), pour l'analyse du pilote.

## 6. Support WhatsApp

Le bouton d'aide de l'application ouvre WhatsApp vers le support SuguPredict,
**+223 90 11 70 51**. Pour un autre numéro, construire l'APK avec
`--dart-define=SUPPORT_WHATSAPP=223XXXXXXXX`.

Le message contient l'identifiant de la boutique : cherchez-le dans la console (fiche boutique) pour
voir son statut et sa dernière synchronisation.

## 7. Questions fréquentes du support

| Demande | Réponse |
| --- | --- |
| « J'ai oublié mon mot de passe » (gérant) | Réinitialiser l'accès du gérant |
| « J'ai oublié mon mot de passe » (employé) | Le gérant redonne un mot de passe provisoire depuis Employés |
| « Mes ventes n'apparaissent pas » | Fiche boutique → dernière synchronisation du téléphone ; demander d'ouvrir l'application avec du réseau |
| « Une opération est refusée » | Le gérant la voit dans Opérations à vérifier, avec le motif ; elle est à ressaisir |
| Téléphone perdu ou volé | Le gérant désactive l'employé ; en cas de doute, réinitialiser l'accès du gérant |
