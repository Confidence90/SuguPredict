import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/synchro/service_synchro.dart';
import 'package:sugupredict/data/ventes/service_vente.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/panier.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

Map<String, dynamic> chgt(
  int seq,
  String entite,
  Map<String, dynamic> donnees,
) => {
  'seq': seq,
  'entite': entite,
  'id': donnees['id'] ?? donnees['produit_id'],
  'operation': 'upsert',
  'version': 1,
  'donnees': donnees,
};

final unitePiece = {
  'id': 'u-piece',
  'code': 'piece',
  'libelle': 'Pièce',
  'decimale': false,
  'archive': false,
};
final uniteKg = {
  'id': 'u-kg',
  'code': 'kg',
  'libelle': 'Kilogramme',
  'decimale': true,
  'archive': false,
};

Map<String, dynamic> produitJson(
  String id,
  String nom, {
  int prix = 600,
  String unite = 'u-piece',
}) => {
  'id': id,
  'nom': nom,
  'nom_recherche': normaliserRecherche(nom),
  'categorie_id': null,
  'unite_id': unite,
  'code_barres': '',
  'prix_vente': prix,
  'prix_achat_moyen': 400,
  'seuil_minimum': '2.000',
  'archive': false,
};

const membre = Membre(id: 'm-caissier', role: Role.caissier, prefixeRecu: 'C1');

void main() {
  late BaseLocale base;
  late MockApi api;
  late ServiceSynchro synchro;

  setUp(() {
    base = baseMemoire();
    api = MockApi();
    synchro = ServiceSynchro(base, api);
    when(
      () => api.enregistrerAppareil(
        id: any(named: 'id'),
        modele: any(named: 'modele'),
        versionApp: any(named: 'versionApp'),
      ),
    ).thenAnswer((_) async {});
  });

  tearDown(() => base.close());

  void pageUnique(List<Map<String, dynamic>> changements, {int seqMax = 10}) {
    when(() => api.tirer(any(), limite: any(named: 'limite'))).thenAnswer(
      (_) async => {
        'changements': changements,
        'seq_max': seqMax,
        'encore': false,
      },
    );
  }

  Future<void> catalogueDeBase() async {
    pageUnique([
      // Le stock arrive avant le produit dans la page : l'ordre d'application le corrige.
      chgt(5, 'stock', {'produit_id': 'p-lait', 'quantite': '10.000'}),
      chgt(3, 'produit', produitJson('p-lait', 'Lait Nido 400 g')),
      chgt(1, 'unite', unitePiece),
      chgt(2, 'unite', uniteKg),
      chgt(4, 'categorie', {
        'id': 'c1',
        'nom': 'Épicerie',
        'ordre': 0,
        'archive': false,
      }),
    ]);
    await synchro.tirer();
  }

  group('pull', () {
    test(
      'applique unités, catégories, produits et stocks ; garde le curseur',
      () async {
        await catalogueDeBase();
        final lait = await base.produit('p-lait');
        expect(lait!.stock, 10000);
        expect(lait.seuilMinimum, 2000);
        expect(lait.nomRecherche, 'lait nido 400 g');
        expect(await base.lireMeta('dernier_seq'), '10');
        expect((await base.categoriesActives().first).single.nom, 'Épicerie');
      },
    );

    test('pagination : suit le curseur jusqu’à encore = false', () async {
      final appels = <int>[];
      when(() => api.tirer(any(), limite: any(named: 'limite')))
          .thenAnswer((inv) async {
            final depuis = inv.positionalArguments.first as int;
            appels.add(depuis);
            return depuis == 0
                ? {
                    'changements': [chgt(1, 'unite', unitePiece)],
                    'seq_max': 1,
                    'encore': true,
                  }
                : {
                    'changements': [chgt(2, 'unite', uniteKg)],
                    'seq_max': 2,
                    'encore': false,
                  };
          });
      await synchro.tirer();
      expect(appels, [0, 1]);
      expect((await base.unitesActives().first).length, 2);
      expect(await base.lireMeta('dernier_seq'), '2');
    });

    test('le stock reçu tient compte des ventes encore en attente', () async {
      await catalogueDeBase();
      when(() => api.pousser(any(), any()))
          .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
      final vente = ServiceVente(base, synchro);
      await vente.encaisser(
        membre: membre,
        panier: Panier([
          LignePanier(
            produitId: 'p-lait',
            nom: 'Lait',
            prixUnitaire: 600,
            quantite: 3000,
            decimale: false,
          ),
        ]),
        mode: ModeReglement.especes,
      );
      expect((await base.produit('p-lait'))!.stock, 7000);
      // Le serveur n'a pas encore la vente : il renvoie 10 ; le téléphone affiche 7.
      pageUnique([
        chgt(11, 'stock', {'produit_id': 'p-lait', 'quantite': '10.000'}),
      ], seqMax: 11);
      await synchro.tirer();
      expect((await base.produit('p-lait'))!.stock, 7000);
    });

    test('changer de boutique vide le catalogue local', () async {
      await catalogueDeBase();
      await synchro.preparer(profilTest(Role.caissier));
      expect(await base.produit('p-lait'), isNull);
      expect(await base.lireMeta('dernier_seq'), isNull);
      await base.ecrireMeta('dernier_seq', '42');
      await synchro.preparer(
        profilTest(Role.caissier),
      ); // même boutique : rien n'est vidé
      expect(await base.lireMeta('dernier_seq'), '42');
    });
  });

  group('push', () {
    Future<String> venteEnAttente() async {
      when(() => api.pousser(any(), any()))
          .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
      final r = await ServiceVente(base, synchro).encaisser(
        membre: membre,
        panier: const Panier([
          LignePanier(
            produitId: 'p-lait',
            nom: 'Lait',
            prixUnitaire: 600,
            quantite: 1000,
            decimale: false,
          ),
        ]),
        mode: ModeReglement.especes,
      );
      expect(r.etat, EtatEnvoi.enAttente);
      return (await base.operationsEnAttente(membre.id)).single.opId;
    }

    test('appliquée, puis plus rien à envoyer', () async {
      final opId = await venteEnAttente();
      when(() => api.pousser(any(), any())).thenAnswer(
        (_) async => {
          'resultats': [
            {'op_id': opId, 'statut': 'appliquee'},
          ],
          'seq_serveur': 12,
        },
      );
      final bilan = await synchro.pousser(membre.id);
      expect(bilan.appliquees, 1);
      expect(bilan.restantes, 0);
      final envoye = verify(() => api.pousser(captureAny(), captureAny()))
          .captured;
      final ops = envoye[1] as List<Map<String, dynamic>>;
      expect(ops.single['op_id'], opId);
      expect(ops.single['membre_id'], membre.id);
      expect((ops.single['payload'] as Map)['numero'], 'C1-000001');
    });

    test('doublon : traité comme le statut initial', () async {
      final opId = await venteEnAttente();
      when(() => api.pousser(any(), any())).thenAnswer(
        (_) async => {
          'resultats': [
            {'op_id': opId, 'statut': 'doublon', 'statut_initial': 'appliquee'},
          ],
        },
      );
      expect((await synchro.pousser(membre.id)).appliquees, 1);
    });

    test('rejetée : conservée avec son motif, jamais renvoyée', () async {
      final opId = await venteEnAttente();
      when(() => api.pousser(any(), any())).thenAnswer(
        (_) async => {
          'resultats': [
            {
              'op_id': opId,
              'statut': 'rejetee',
              'motif': 'donnees_invalides',
              'detail': {'lignes': 'produit inconnu'},
            },
          ],
        },
      );
      expect((await synchro.pousser(membre.id)).rejetees, 1);
      final op = await (base.select(
        base.operations,
      )..where((o) => o.opId.equals(opId))).getSingle();
      expect(op.etat, 'rejetee');
      expect(op.motif, 'donnees_invalides');
      expect(jsonDecode(op.detail!), {'lignes': 'produit inconnu'});
      expect(op.tentatives, 2);
      clearInteractions(api);
      await synchro.pousser(membre.id);
      verifyNever(() => api.pousser(any(), any()));
    });

    test('erreur réseau : l’opération reste en attente', () async {
      await venteEnAttente();
      await expectLater(synchro.pousser(membre.id), throwsA(isA<ErreurApi>()));
      expect((await base.operationsEnAttente(membre.id)).length, 1);
    });

    test('n’envoie que les opérations du membre connecté', () async {
      await venteEnAttente();
      expect(await base.operationsEnAttente('autre-membre'), isEmpty);
    });
  });

  group('appareil et compteur', () {
    test('identifiant d’appareil stable', () async {
      final a = await synchro.appareilId();
      expect(await synchro.appareilId(), a);
    });

    test('enregistré une fois par membre', () async {
      await synchro.enregistrerAppareil('m1');
      await synchro.enregistrerAppareil('m1');
      verify(
        () => api.enregistrerAppareil(
          id: any(named: 'id'),
          modele: any(named: 'modele'),
          versionApp: any(named: 'versionApp'),
        ),
      ).called(1);
    });

    test(
      'le compteur des reçus reprend après le dernier numéro du serveur',
      () async {
        await synchro.ajusterCompteur('C1', 'C1-000041');
        expect(await base.lireMeta('compteur_C1'), '41');
        await synchro.ajusterCompteur('C1', 'C1-000007'); // jamais en arrière
        expect(await base.lireMeta('compteur_C1'), '41');
      },
    );
  });

  test(
    'SP-24 : recherche locale en moins d’une seconde sur 1 000 produits',
    () async {
      await base.batch((b) {
        b.insertAll(base.produits, [
          for (var i = 0; i < 1000; i++)
            ProduitsCompanion.insert(
              id: 'p$i',
              nom: 'Produit $i',
              nomRecherche: i == 777 ? 'cafe touba' : 'produit $i',
              uniteId: 'u-piece',
              prixVente: 100,
            ),
        ]);
      });
      final chrono = Stopwatch()..start();
      final resultats = await base.rechercherProduits('Café').first;
      chrono.stop();
      expect(resultats.single.id, 'p777');
      expect(chrono.elapsedMilliseconds, lessThan(1000));
      expect(
        (await base.rechercherProduits('produit').first).length,
        50,
      ); // limite d'affichage
    },
  );
}
