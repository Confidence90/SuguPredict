# Guide de l'utilisateur — SuguPredict

Pour le gérant et ses employés. Version du pilote, à relire avec deux commerçants pilotes avant
diffusion.

> Les chiffres de SuguPredict (bénéfice, marge, valeur du stock) sont des **estimations de gestion,
> pas une comptabilité certifiée**. Ils dépendent des prix d'achat saisis.

## 1. Avant de commencer

- Un téléphone Android (l'application est testée sur Infinix Note 11).
- Un numéro de téléphone malien pour le compte du gérant.
- Pendant le pilote, le compte est **activé par l'équipe SuguPredict** après un appel : comptez
  quelques heures après l'inscription.

## 2. Premier lancement (gérant)

1. Ouvrez l'application, touchez **Créer un compte**, saisissez votre nom, votre numéro et un mot de
   passe.
2. Une fois le compte activé, connectez-vous et **créez votre boutique** (nom, téléphone, ville).
3. L'accueil affiche la carte **Premiers pas**. Suivez les trois étapes dans l'ordre :
   - **Ajouter vos produits** : nom, prix de vente, prix d'achat, stock de départ, seuil d'alerte.
     Le prix d'achat sert au calcul du bénéfice estimé ; sans lui, la vente compte mais sa marge
     est inconnue.
   - **Faire une première vente** pour essayer la caisse.
   - **Ajouter un employé** si quelqu'un d'autre vend ou range le stock.

   La carte disparaît quand les trois étapes sont faites. Vous pouvez aussi la masquer.

## 3. Les rôles

| Rôle | Ce qu'il fait |
| --- | --- |
| Gérant | Tout : produits, prix, employés, annulations, inventaire, dépenses, rapports |
| Caissier | Ventes, ventes à crédit, remboursements, clôture de caisse |
| Magasinier | Réceptions, ajustements de stock, comptage d'inventaire |
| Comptable | Rapports, exports et journal, sur la **console web** seulement |

Chacun ne voit sur l'accueil que les modules permis par son rôle.

**Ajouter un employé** : Employés → Ajouter. Saisissez son nom, son numéro, son rôle et un mot de
passe provisoire. Donnez-lui ce mot de passe : il le changera à sa première connexion.
**Désactiver** un employé lui retire l'accès tout de suite, même sur un téléphone déjà connecté.

## 4. Vendre

1. **Caisse** : tapez deux lettres du produit, ou touchez l'icône de scan en haut et visez le
   code-barres : le produit va droit au panier. Un code inconnu est signalé ; le gérant l'ajoute
   dans la fiche du produit (même icône à côté du champ « Code-barres »).
2. Pour un produit au kilo ou au litre, saisissez la quantité avec la virgule (ex. 1,5).
3. **Encaisser** : espèces (la monnaie à rendre s'affiche), mobile money ou autre.
4. **Remise** : jusqu'au plafond fixé par le gérant, le caissier la donne seul ; au-delà, le gérant
   tape son code PIN sur le téléphone du caissier.
5. **Vente à crédit** : choisissez ou créez le client, saisissez l'acompte éventuel. Un message
   prévient si le plafond de crédit du client est dépassé.
6. Le **reçu** se partage par SMS ou WhatsApp (texte) ou en PDF, ou s'imprime : bouton
   **Imprimer**.

**Imprimante de reçus (Zjiang ZJ-5802LD, 58 mm)** : une fois, allumez l'imprimante, puis dans les
réglages Bluetooth du téléphone appairez « ZJ-5802LD » (ou « BlueTooth Printer ») avec le code
0000 ou 1234. Au premier **Imprimer**, SuguPredict demande l'accès aux « Appareils à proximité »
puis la liste des appareils appairés : l'icône de reçu imprime une page d'essai, toucher le nom
choisit l'imprimante. Ensuite, **Imprimer** imprime directement. Si l'imprimante ne répond pas
(éteinte, batterie vide, trop loin), un message le dit et propose d'en choisir une autre. Les
accents ne sont pas imprimés (« Keita » pour « Kéïta ») : c'est voulu, ces imprimantes les
affichent mal.

**Sans réseau**, la vente est enregistrée sur le téléphone et part seule au retour du réseau.
L'accueil indique le nombre d'opérations en attente et l'heure de la dernière synchronisation.
Ne désinstallez pas l'application tant que des opérations attendent.

**Annuler une vente** (gérant) : Ventes du jour → la vente → Annuler, avec un motif. Le stock est
remis et l'annulation est inscrite au journal.

## 5. Stock

- **Réception** (gérant, magasinier) : fournisseur, produits, quantités, prix d'achat.
- **Stock** : les produits sous le seuil apparaissent en premier avec la quantité à commander.
- **Ajustement** (casse, péremption, vol, erreur) : depuis la fiche stock du produit, avec un motif.
- **Inventaire** : choisissez les rayons, comptez ; le comptage reste sur le téléphone si vous
  êtes interrompu. Le gérant voit les écarts en quantité et en FCFA avant de valider.

Un produit vendu alors que le stock affiché était à zéro reste vendu : le stock devient négatif.
Corrigez par une réception ou un ajustement.

## 6. Dettes et dépenses

- **Dettes clients** : triées par montant ou par ancienneté. Un remboursement donne un reçu texte.
- **Dépenses** (gérant) : loyer, transport, électricité… Elles entrent dans le bénéfice estimé.

## 7. Le soir : clôture de caisse

1. Ouvrez **Clôture de caisse** avec du réseau (les ventes des autres téléphones doivent être
   arrivées).
2. L'écran montre le **solde théorique** : ventes comptant + remboursements reçus − dépenses.
3. Comptez billets et pièces, saisissez le montant, ajoutez une note si besoin.
4. L'**écart** s'affiche avant de valider. Une clôture peut être refaite dans la journée ; la
   précédente reste au journal.

## 8. Tableau de bord (téléphone)

Le gérant voit sur l'accueil la carte **Aujourd'hui** : ventes, bénéfice estimé, comparaison avec
hier. Le module **Tableau de bord** ajoute les 7 derniers jours, les meilleures ventes et les
produits à commander. Ces chiffres demandent du réseau.

Le module **À commander** (gérant, magasinier, comptable) dit quoi racheter pour tenir 7, 14 ou
30 jours : rupture, urgent (le stock finira avant la livraison), à prévoir. La quantité conseillée
vient des ventes des 4 dernières semaines et du délai de livraison du fournisseur. C'est une
**estimation** : relisez-la avant de commander, surtout pour un produit marqué « estimation fragile »
(peu de ventes).

## 9. Console web (gérant et comptable)

Adresse donnée par l'équipe SuguPredict. Connectez-vous avec le même numéro et le même mot de passe,
puis choisissez la boutique.

| Rubrique | Contenu |
| --- | --- |
| Tableau de bord | La journée, comparée à hier, et les 7 derniers jours |
| Ventes | Chiffre d'affaires par jour, semaine ou mois ; 10 produits les plus vendus en quantité et en FCFA |
| Marges | Marge estimée par produit et par catégorie |
| À commander | La même prévision que sur le téléphone, avec le coût estimé |
| Import catalogue | Téléchargez le modèle, remplissez-le dans Excel, enregistrez en CSV, **Vérifier** puis **Importer** (gérant) |
| Exports | Ventes, stock, dépenses en CSV (tableur) ou PDF |
| Journal | Qui a fait quoi, quand : filtres par employé, action et période |
| Employés | Ajouter, changer de rôle, désactiver (gérant) |

Le fichier CSV s'ouvre dans Excel ou LibreOffice (séparateur point-virgule). Chaque export porte la
mention « estimation ».

## 10. Aide

Le module **Aide** répond aux questions courantes. Le bouton **Écrire au support sur WhatsApp**
ouvre une conversation avec l'identifiant de votre boutique déjà écrit : gardez-le dans le message.

Mot de passe oublié : écrivez au support, qui vous donnera un mot de passe provisoire à changer à la
connexion.
