/// Test de contrat contre un vrai backend SuguPredict.
///
/// Ignoré par défaut. Pour le lancer, démarrer l'API puis :
///   flutter test test/contrat_api_test.dart \
///     --dart-define=API_CONTRAT=http://localhost:8000/api/v1 \
///     --dart-define=GERANT_TELEPHONE=+22376000001 --dart-define=GERANT_MDP=…
/// Le gérant doit exister, être activé et n'avoir aucune boutique.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/operations/service_operations.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/remote/client_api.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/data/synchro/service_synchro.dart';
import 'package:sugupredict/data/ventes/service_vente.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/panier.dart';
import 'package:sugupredict/domain/stock.dart';
import 'package:uuid/uuid.dart';

import 'outils.dart';

const _url = String.fromEnvironment('API_CONTRAT');
const _telephone = String.fromEnvironment('GERANT_TELEPHONE');
const _motDePasse = String.fromEnvironment('GERANT_MDP');

void main() {
  test(
    'parcours gérant puis caissier sur le vrai serveur',
    () async {
      final stockage = StockageMemoire();
      final api = ApiSugupredict(ClientApi(urlBase: _url, stockage: stockage));

      // Connexion du gérant (activé à la main, sans boutique).
      final connexion = await api.connexion(
        telephone: _telephone,
        motDePasse: _motDePasse,
      );
      expect(connexion.boutiques, isEmpty);
      stockage.jetons = connexion.jetons;

      // Création de la boutique : jetons rattachés à la boutique.
      stockage.jetons = await api.creerBoutique(
        nom: 'Boutique contrat',
        adresse: 'Bamako',
      );
      final profil = await api.moi();
      expect(profil.membre!.role, Role.gerant);
      expect(profil.boutique!.nom, 'Boutique contrat');
      expect(profil.boutique!.finEssai, isNotNull);
      expect(profil.permissions, contains('membres.gerer'));

      // Ajout d'un caissier.
      final numero = '+2236${Random().nextInt(9000000) + 1000000}';
      final caissier = await api.ajouterEmploye(
        telephone: numero,
        nomComplet: 'Caissier contrat',
        role: Role.caissier,
        motDePasseProvisoire: 'Provisoire-2027',
      );
      expect(caissier.prefixeRecu, 'C1');
      expect((await api.employes()).map((e) => e.id), contains(caissier.id));

      // Le caissier se connecte et doit changer son mot de passe.
      final c = await api.connexion(
        telephone: numero,
        motDePasse: 'Provisoire-2027',
      );
      expect(c.utilisateur.doitChangerMotDePasse, isTrue);
      expect(c.boutiques.single.role, Role.caissier);
      final jetonsGerant = stockage.jetons!;
      stockage.jetons = c.jetons;
      stockage.jetons = await api.choisirBoutique(
        c.boutiques.single.boutiqueId,
      );
      stockage.jetons = await api.changerMotDePasse(
        ancien: 'Provisoire-2027',
        nouveau: 'Caissier-Sugu-77',
      );
      final profilCaissier = await api.moi();
      final jetonsCaissier = stockage.jetons!;
      expect(profilCaissier.utilisateur.doitChangerMotDePasse, isFalse);
      expect(profilCaissier.permissions, isNot(contains('membres.gerer')));

      // SP-13 côté serveur : le caissier ne peut pas lister les employés.
      await expectLater(
        api.employes(),
        throwsA(
          isA<ErreurApi>().having((e) => e.code, 'code', 'permission_refusee'),
        ),
      );

      // Sprint 2 — le gérant crée une catégorie et un produit avec son stock initial.
      stockage.jetons = jetonsGerant;
      const uuid = Uuid();
      final categorieId = uuid.v4();
      await api.creerCategorie(id: categorieId, nom: 'Épicerie');
      final produitId = uuid.v4();
      final produit = await api
          .enregistrerProduit(produitId, {
            'nom': 'Café Touba',
            'categorie': categorieId,
            'unite': null,
            'prix_vente': 600,
            'prix_achat_moyen': 450,
            'stock_initial': '10.000',
          }, nouveau: true)
          .catchError((Object e) => <String, dynamic>{'erreur': e});
      // L'unité est obligatoire : la première tentative sans unité est refusée.
      expect(produit['erreur'], isA<ErreurApi>());

      // Le caissier synchronise son téléphone : il reçoit unités et catégorie.
      stockage.jetons = jetonsCaissier;
      final base = baseMemoire();
      addTearDown(base.close);
      final synchro = ServiceSynchro(base, api);
      await synchro.synchroniser(profilCaissier);
      final piece = (await base.unitesActives().first).firstWhere(
        (u) => u.code == 'piece',
      );

      stockage.jetons = jetonsGerant;
      await api.enregistrerProduit(produitId, {
        'nom': 'Café Touba',
        'categorie': categorieId,
        'unite': piece.id,
        'prix_vente': 600,
        'prix_achat_moyen': 450,
        'stock_initial': '10.000',
      }, nouveau: true);

      // Le caissier tire le produit (recherche sans accents) puis vend 2 unités.
      stockage.jetons = jetonsCaissier;
      await synchro.tirer();
      final trouves = await base.rechercherProduits('cafe').first;
      expect(trouves.single.stock, 10000);
      final resultat = await ServiceVente(base, synchro).encaisser(
        membre: profilCaissier.membre!,
        panier: Panier([
          LignePanier(
            produitId: produitId,
            nom: 'Café Touba',
            prixUnitaire: 600,
            quantite: 2000,
            decimale: false,
          ),
        ]),
        mode: ModeReglement.especes,
        montantRecu: 2000,
      );
      expect(resultat.etat, EtatEnvoi.appliquee);
      expect(resultat.numero, 'C1-000001');
      expect(resultat.rendu, 800);

      // Renvoyer la même opération ne crée pas de doublon (SP-62).
      final op = (await base.select(base.operations).get()).single;
      final renvoi = await api.pousser(await synchro.appareilId(), [
        {
          'op_id': op.opId,
          'type': op.type,
          'occurred_at': op.occurredAt.toUtc().toIso8601String(),
          'membre_id': op.membreId,
          'payload': jsonDecode(op.payload),
        },
      ]);
      expect((renvoi['resultats'] as List).single['statut'], 'doublon');

      await synchro.tirer();
      expect((await base.produit(produitId))!.stock, 8000);
      expect((await api.moi()).dernierNumeroRecu, 'C1-000001');

      // Sprint 3 — client créé hors ligne, vente à crédit avec remise autorisée par le gérant.
      final operations = ServiceOperations(base);
      final client = await operations.creerClient(
        profilCaissier.membre!,
        nom: 'Moussa contrat',
        plafondCredit: 500,
      );
      final credit = await ServiceVente(base, synchro).encaisser(
        membre: profilCaissier.membre!,
        panier: Panier([
          LignePanier(
            produitId: produitId,
            nom: 'Café Touba',
            prixUnitaire: 600,
            quantite: 2000,
            decimale: false,
          ),
        ]),
        mode: ModeReglement.especes,
        remise: 200,
        remiseAutoriseePar: profil.membre!.id,
        client: client,
        montantCredit: 1000,
      );
      expect(credit.etat, EtatEnvoi.appliquee, reason: credit.motif);
      await synchro.tirer();
      expect((await base.client(client.id))!.solde, 1000);
      expect((await base.produit(produitId))!.stock, 6000);

      // Le gérant voit les deux ventes, annule celle à crédit et reçoit 5 cafés.
      stockage.jetons = jetonsGerant;
      final ventesJour = await api.ventes();
      expect(
        ventesJour.map((v) => v.numero),
        containsAll(['C1-000001', 'C1-000002']),
      );
      final baseGerant = baseMemoire();
      addTearDown(baseGerant.close);
      final synchroGerant = ServiceSynchro(baseGerant, api);
      final opsGerant = ServiceOperations(baseGerant);
      await opsGerant.annulerVente(
        profil.membre!,
        venteId: credit.venteId,
        motif: 'Test de contrat',
      );
      await opsGerant.enregistrerReception(
        profil.membre!,
        lignes: [
          LigneSaisieReception(
            produitId: produitId,
            quantite: 5000,
            prixAchatUnitaire: 600,
          ),
        ],
      );
      final bilan = await synchroGerant.synchroniser(profil);
      expect(bilan.rejetees, 0);
      final annulee = (await api.ventes()).firstWhere(
        (v) => v.id == credit.venteId,
      );
      expect(annulee.annulee, isTrue);

      stockage.jetons = jetonsCaissier;
      await synchro.tirer();
      expect((await base.client(client.id))!.solde, 0);
      expect((await base.produit(produitId))!.stock, 6000 + 2000 + 5000);

      // Sprint 4 — le gérant ajuste, compte et valide un inventaire, note une dépense ;
      // le caissier encaisse un remboursement.
      stockage.jetons = jetonsGerant;
      await opsGerant.ajusterStock(
        profil.membre!,
        produitId: produitId,
        quantite: -1000,
        motif: MotifAjustement.casse,
      );
      await opsGerant.envoyerInventaire(
        profil.membre!,
        BrouillonInventaire(
          id: opsGerant.nouvelIdentifiant(),
          categories: [categorieId],
        ).avecCompte(produitId, 10000),
        valider: true,
      );
      await opsGerant.enregistrerDepense(
        profil.membre!,
        categorie: 'transport',
        montant: 2500,
        date: DateTime.now(),
      );
      expect((await synchroGerant.synchroniser(profil)).rejetees, 0);
      expect((await api.inventaires()).first.statut, 'valide');
      final types = (await api.mouvements(produitId)).map((m) => m.type);
      expect(
        types,
        containsAll(['inventaire', 'ajustement', 'reception', 'vente']),
      );
      final mois = DateTime.now().toUtc();
      final jour = '${mois.year}-${mois.month.toString().padLeft(2, '0')}';
      expect(
        (await api.depenses(
          du: '$jour-01',
          au: '$jour-28',
        )).map((d) => d.montant),
        contains(2500),
      );

      stockage.jetons = jetonsCaissier;
      await operations.enregistrerRemboursement(
        profilCaissier.membre!,
        clientId: client.id,
        montant: 100,
      );
      final bilanCaissier = await synchro.synchroniser(profilCaissier);
      expect(bilanCaissier.rejetees, 0);
      expect((await base.produit(produitId))!.stock, 10000);
      stockage.jetons = jetonsGerant;
      expect(await api.rejets(), isEmpty);

      // Sprint 5 — tableau de bord, calcul de caisse, clôture par la file.
      final tableau = await api.tableauDeBord();
      expect(tableau.aujourdhui.ventesNombre, greaterThan(0));
      expect(tableau.avertissement, contains('Estimation'));
      final aujourdhui = jourIso(DateTime.now().toUtc());
      final caisse = await api.caisse(aujourdhui);
      expect(caisse.ventesNombre, greaterThan(0));
      await opsGerant.cloturerCaisse(
        profil.membre!,
        jour: DateTime.now().toUtc(),
        montantCompte: 100,
      );
      expect((await synchroGerant.synchroniser(profil)).rejetees, 0);
      final apres = await api.caisse(aujourdhui);
      expect(apres.cloture?.ecart, 100 - caisse.soldeTheorique);

      // SP-15 : le gérant désactive le caissier.
      stockage.jetons = jetonsGerant;
      final desactive = await api.modifierEmploye(caissier.id, actif: false);
      expect(desactive.actif, isFalse);
    },
    skip: _url.isEmpty
        ? 'Définir --dart-define=API_CONTRAT pour lancer ce test.'
        : false,
  );
}
