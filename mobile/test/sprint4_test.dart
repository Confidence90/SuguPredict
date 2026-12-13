import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/operations/service_operations.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/synchro/service_synchro.dart';
import 'package:sugupredict/domain/gestion.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/panier.dart';
import 'package:sugupredict/domain/stock.dart';
import 'package:sugupredict/features/accueil/ecran_accueil.dart';
import 'package:sugupredict/features/dettes/ecran_dettes.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

const magasinier = Membre(id: 'm2', role: Role.magasinier, prefixeRecu: 'M1');

Produit produit(
  String id, {
  int stock = 0,
  int seuil = 0,
  int pam = 0,
  String? categorie,
}) => Produit(
  id: id,
  nom: id,
  nomRecherche: id,
  categorieId: categorie,
  uniteId: 'u',
  codeBarres: '',
  prixVente: 0,
  prixAchatMoyen: pam,
  seuilMinimum: seuil,
  stock: stock,
  archive: false,
);

void main() {
  group('état du stock (SP-44, SP-45)', () {
    test(
      'sous le seuil en premier, valeur par catégorie, stock négatif à zéro',
      () {
        final etat = EtatStock(
          [
            produit('eau', stock: 24000, seuil: 6000, pam: 200, categorie: 'b'),
            produit('lait', stock: 10000, seuil: 12000, pam: 400),
            produit('sucre', stock: -2000, pam: 500),
          ],
          {'b': 'Boissons'},
        );
        expect(etat.produits.first.id, 'lait');
        expect(etat.nombreSousSeuil, 1);
        expect(aCommander(etat.produits.first), 2000);
        expect(etat.valeurTotale, 4800 + 4000);
        expect(
          {for (final c in etat.categories) c.nom: c.valeur},
          {'Boissons': 4800, 'Sans catégorie': 4000},
        );
      },
    );

    test('au seuil exactement : alerte ; seuil nul : jamais', () {
      expect(sousSeuil(produit('a', stock: 5000, seuil: 5000)), isTrue);
      expect(sousSeuil(produit('b', stock: -1000)), isFalse);
    });
  });

  group('inventaire (SP-42)', () {
    test('brouillon gardé en JSON, écarts estimés', () {
      var b = const BrouillonInventaire(id: 'i1', categories: ['b', 'null']);
      b = b
          .avecCompte('eau', 21000)
          .avecCompte('lait', 11000)
          .avecCompte('lait', 9000);
      final relu = BrouillonInventaire.depuisJson(b.enJson());
      expect(relu.comptes, {'eau': 21000, 'lait': 9000});
      expect(relu.concerne(produit('x')), isTrue);
      expect(relu.concerne(produit('y', categorie: 'autre')), isFalse);
      final ecarts = ecartsLocaux(relu, [
        produit('eau', stock: 24000, pam: 200),
        produit('lait', stock: 10000, pam: 400),
        produit('riz', stock: 5000, pam: 100),
      ]);
      expect(
        [for (final e in ecarts) (e.produit.id, e.ecart, e.valeur)],
        [('eau', -3000, -600), ('lait', -1000, -400)],
      );
    });
  });

  group('opérations du sprint 4', () {
    late BaseLocale base;
    late ServiceOperations ops;

    setUp(() async {
      base = baseMemoire();
      ops = ServiceOperations(
        base,
        horloge: () => DateTime.utc(2027, 2, 3, 10, 41),
      );
      await base
          .into(base.produits)
          .insert(
            ProduitsCompanion.insert(
              id: 'lait',
              nom: 'Lait',
              nomRecherche: 'lait',
              uniteId: 'u',
              prixVente: 600,
              stock: const Value(10000),
            ),
          );
      await base
          .into(base.clients)
          .insert(
            ClientsCompanion.insert(
              id: 'c1',
              nom: 'Moussa',
              solde: const Value(3000),
            ),
          );
    });

    tearDown(() => base.close());

    Future<Map<String, dynamic>> derniere() async =>
        jsonDecode((await base.select(base.operations).get()).last.payload)
            as Map<String, dynamic>;

    test('ajustement : stock local, quantité signée, motif', () async {
      await ops.ajusterStock(
        magasinier,
        produitId: 'lait',
        quantite: -2000,
        motif: MotifAjustement.casse,
      );
      expect((await base.produit('lait'))!.stock, 8000);
      final p = await derniere();
      expect(p['quantite'], '-2.000');
      expect(p['motif'], 'casse');
      expect(
        () => ops.ajusterStock(
          magasinier,
          produitId: 'lait',
          quantite: 1000,
          motif: MotifAjustement.autre,
        ),
        throwsArgumentError,
      );
    });

    test('remboursement : dette baissée, reçu texte', () async {
      await ops.enregistrerRemboursement(
        magasinier,
        clientId: 'c1',
        montant: 1000,
        mode: ModeReglement.mobileMoney,
      );
      expect((await base.client('c1'))!.solde, 2000);
      expect((await derniere())['mode'], 'mobile_money_declare');
      final recu = texteRecuRemboursement(
        boutique: 'Alimentation Awa',
        client: 'Moussa',
        montant: 1000,
        mode: ModeReglement.especes,
        resteDu: 2000,
        date: DateTime.utc(2027, 2, 3, 10, 41),
      );
      expect(recu, contains('Reste dû'));
      expect(recu, contains('Moussa'));
    });

    test('dépense : création complète puis modification partielle', () async {
      await ops.enregistrerDepense(
        magasinier,
        categorie: 'transport',
        montant: 2500,
        date: DateTime(2027, 2, 3),
        note: ' Taxi ',
      );
      final p = await derniere();
      expect(p['date'], '2027-02-03');
      expect(p['note'], 'Taxi');
      await ops.enregistrerDepense(
        magasinier,
        id: p['id'] as String,
        archive: true,
      );
      expect(await derniere(), {'id': p['id'], 'archive': true});
      expect(
        () => ops.enregistrerDepense(magasinier, montant: 10),
        throwsArgumentError,
      );
    });

    test('inventaire : comptage puis validation dans le bon ordre', () async {
      final b = const BrouillonInventaire(
        id: 'i1',
        categories: ['null', 'cat'],
      ).avecCompte('lait', 9500);
      await ops.envoyerInventaire(magasinier, b, valider: true);
      final liste = await base.select(base.operations).get();
      expect(liste.map((o) => o.type), [
        'inventaire.compter',
        'inventaire.valider',
      ]);
      final p = jsonDecode(liste.first.payload) as Map<String, dynamic>;
      expect(p['categories'], ['cat']);
      expect(p['lignes'].single, {
        'produit_id': 'lait',
        'quantite_comptee': '9.500',
      });
    });

    test('le pull garde ajustements et remboursements en attente', () async {
      await ops.ajusterStock(
        magasinier,
        produitId: 'lait',
        quantite: -1000,
        motif: MotifAjustement.vol,
      );
      await ops.enregistrerRemboursement(
        magasinier,
        clientId: 'c1',
        montant: 500,
      );
      final synchro = ServiceSynchro(base, MockApi());
      await synchro.appliquerChangements([
        {
          'entite': 'stock',
          'donnees': {'produit_id': 'lait', 'quantite': '10.000'},
        },
        {
          'entite': 'client',
          'donnees': {
            'id': 'c1',
            'nom': 'Moussa',
            'telephone': '',
            'plafond_credit': null,
            'solde_du': 3000,
            'dette_depuis': '2027-01-15T09:00:00Z',
            'archive': false,
          },
        },
      ]);
      expect((await base.produit('lait'))!.stock, 9000);
      final c = (await base.client('c1'))!;
      expect(c.solde, 2500);
      expect(c.detteDepuis!.toUtc(), DateTime.utc(2027, 1, 15, 9));
    });
  });

  test('modèles lus sur le serveur', () {
    final m = Mouvement.fromJson({
      'type': 'ajustement',
      'quantite': '-2.000',
      'motif': 'casse',
      'note': '',
      'auteur': 'Issa',
      'occurred_at': '2027-02-03T10:41:00Z',
    });
    expect((m.libelle, m.quantite), ('Ajustement', -2000));
    final r = Rejet.fromJson({
      'type': 'stock.ajuster',
      'motif': 'permission_refusee',
      'occurred_at': '2027-02-03T10:41:00Z',
      'auteur': 'Awa',
      'detail': null,
    });
    expect(
      '${r.libelleType} · ${r.libelleMotif}',
      'Ajustement de stock · Droit insuffisant',
    );
  });

  test('indicateur : heure seule le jour même, date sinon', () {
    final maintenant = DateTime(2027, 2, 3, 12);
    expect(
      libelleDerniereSynchro(
        DateTime(2027, 2, 3, 10, 41),
        aJour: true,
        maintenant: maintenant,
      ),
      'À jour · 10:41',
    );
    expect(
      libelleDerniereSynchro(
        DateTime(2027, 2, 1, 18, 5),
        aJour: false,
        maintenant: maintenant,
      ),
      'Dernière synchro 01/02 18:05',
    );
  });
}
