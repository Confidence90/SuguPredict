import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/operations/service_operations.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/data/synchro/arriere_plan.dart';
import 'package:sugupredict/data/synchro/service_synchro.dart';
import 'package:sugupredict/domain/modeles.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

const gerant = Membre(id: 'm-gerant', role: Role.gerant, prefixeRecu: 'X1');

/// Le serveur répond `statut` à toutes les opérations reçues ; garde ce qui a été envoyé.
void repondre(MockApi api, String statut, List<Map<String, dynamic>> envoyes) {
  when(() => api.pousser(any(), any())).thenAnswer((i) async {
    final ops = (i.positionalArguments[1] as List).cast<Map<String, dynamic>>();
    envoyes.addAll(ops);
    return {
      'resultats': [
        for (final o in ops)
          {
            'op_id': o['op_id'],
            'statut': statut,
            if (statut == 'rejetee') 'motif': 'Refusé pour le test',
          },
      ],
    };
  });
}

void main() {
  late BaseLocale base;
  late MockApi api;
  late ServiceSynchro synchro;
  late ServiceOperations ops;

  Future<int> stock(String id) async => (await base.produit(id))!.stock;
  Future<int> solde(String id) async => (await (base.select(
    base.clients,
  )..where((c) => c.id.equals(id))).getSingle()).solde;

  setUp(() async {
    base = baseMemoire();
    api = MockApi();
    synchro = ServiceSynchro(base, api);
    ops = ServiceOperations(base);
    when(() => api.pousser(any(), any()))
        .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
    await base
        .into(base.produits)
        .insert(
          ProduitsCompanion.insert(
            id: 'riz',
            nom: 'Riz 25 kg',
            nomRecherche: 'riz 25 kg',
            uniteId: 'sac',
            prixVente: 16000,
            stock: const Value(10000),
          ),
        );
    await base
        .into(base.clients)
        .insert(
          ClientsCompanion.insert(
            id: 'awa',
            nom: 'Awa',
            solde: const Value(32000),
          ),
        );
  });

  tearDown(() => base.close());

  Future<void> annuler() => ops.annulerVente(
    gerant,
    venteId: 'v1',
    motif: 'Erreur de saisie',
    lignes: [(produitId: 'riz', quantite: 2000)],
    clientId: 'awa',
    montantCredit: 22000,
  );

  group('annulation hors ligne', () {
    test('le stock et la dette sont rétablis tout de suite', () async {
      await annuler();
      expect(await stock('riz'), 12000);
      expect(await solde('awa'), 10000);
    });

    test('le pull garde l’effet de l’annulation encore en attente', () async {
      await annuler();
      await synchro.appliquerChangements([
        {
          'entite': 'stock',
          'donnees': {'produit_id': 'riz', 'quantite': '10.000'},
        },
      ]);
      expect(await stock('riz'), 12000);
    });

    test(
      'le serveur ne reçoit pas les données réservées au téléphone',
      () async {
        final envoyes = <Map<String, dynamic>>[];
        repondre(api, 'appliquee', envoyes);
        await annuler();
        await synchro.pousser(gerant.id);
        expect(envoyes.single['payload'], {
          'vente_id': 'v1',
          'motif': 'Erreur de saisie',
        });
      },
    );

    test(
      'refusée par le serveur : l’effet est retiré, une seule fois',
      () async {
        repondre(api, 'rejetee', []);
        await annuler();
        final bilan = await synchro.pousser(gerant.id);
        expect(bilan.rejetees, 1);
        expect(await stock('riz'), 10000);
        expect(await solde('awa'), 32000);
        // Un second envoi (tâche de fond) ne change plus rien.
        await synchro.pousser(gerant.id);
        expect(await stock('riz'), 10000);
      },
    );
  });

  group('catalogue hors ligne', () {
    test(
      'création : produit utilisable tout de suite, opération en file',
      () async {
        await ops.enregistrerProduit(
          gerant,
          id: 'huile',
          nom: 'Huile Dinor 1 L',
          uniteId: 'litre',
          prixVente: 1500,
          prixAchatMoyen: 1200,
          seuilMinimum: 5000,
          stockInitial: 24000,
        );
        final p = (await base.produit('huile'))!;
        expect(p.nomRecherche, 'huile dinor 1 l');
        expect(p.stock, 24000);
        expect(
          (await base.rechercherProduits('dinor').first).map((p) => p.id),
          ['huile'],
        );
        final op = (await base.select(base.operations).get()).single;
        expect(op.type, 'produit.enregistrer');
        final envoye = payloadServeur(op.payload);
        expect(envoye['stock_initial'], '24.000');
        expect(envoye['seuil_minimum'], '5.000');
        expect(envoye.containsKey('_local'), isFalse);
      },
    );

    test('modification : seuls les champs donnés partent', () async {
      await ops.enregistrerProduit(gerant, id: 'riz', prixVente: 17000);
      expect((await base.produit('riz'))!.prixVente, 17000);
      final op = (await base.select(base.operations).get()).single;
      expect(payloadServeur(op.payload), {'id': 'riz', 'prix_vente': 17000});
    });

    test('modification refusée : les valeurs d’avant reviennent', () async {
      repondre(api, 'rejetee', []);
      await ops.enregistrerProduit(
        gerant,
        id: 'riz',
        prixVente: 17000,
        archive: true,
      );
      await synchro.pousser(gerant.id);
      final p = (await base.produit('riz'))!;
      expect(p.prixVente, 16000);
      expect(p.archive, isFalse);
    });

    test('création refusée : le produit disparaît du téléphone', () async {
      repondre(api, 'rejetee', []);
      await ops.enregistrerProduit(
        gerant,
        id: 'huile',
        nom: 'Huile',
        uniteId: 'litre',
        prixVente: 1500,
      );
      await synchro.pousser(gerant.id);
      expect(await base.produit('huile'), isNull);
    });

    test('catégorie et unité créées hors ligne', () async {
      final cat = await ops.creerCategorie(gerant, nom: ' Épicerie ');
      await ops.creerUnite(
        gerant,
        code: 'botte',
        libelle: 'Botte',
        decimale: false,
      );
      expect((await base.select(base.categories).get()).single.id, cat);
      expect((await base.select(base.operations).get()).map((o) => o.type), [
        'categorie.enregistrer',
        'unite.enregistrer',
      ]);
    });
  });

  group('synchronisation de fond', () {
    test('sans session : rien à faire, tâche terminée', () async {
      expect(
        await synchroniserEnArrierePlan(
          stockage: StockageMemoire(),
          base: base,
          api: api,
        ),
        isTrue,
      );
      verifyNever(() => api.pousser(any(), any()));
    });

    test('sans réseau : Android réessaiera plus tard', () async {
      when(
        () => api.enregistrerAppareil(
          id: any(named: 'id'),
          modele: any(named: 'modele'),
          versionApp: any(named: 'versionApp'),
        ),
      ).thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
      final stockage = StockageMemoire()
        ..profil = profilTest(Role.caissier)
        ..jetons = jetonsTest;
      expect(
        await synchroniserEnArrierePlan(
          stockage: stockage,
          base: base,
          api: api,
        ),
        isFalse,
      );
    });

    test('avec réseau : la file part et la synchro est datée', () async {
      when(
        () => api.enregistrerAppareil(
          id: any(named: 'id'),
          modele: any(named: 'modele'),
          versionApp: any(named: 'versionApp'),
        ),
      ).thenAnswer((_) async {});
      final envoyes = <Map<String, dynamic>>[];
      repondre(api, 'appliquee', envoyes);
      when(() => api.tirer(any())).thenAnswer(
        (_) async => {'changements': [], 'seq_max': 3, 'encore': false},
      );
      final caissier = profilTest(Role.caissier);
      await ops.creerClient(caissier.membre!, nom: 'Moussa');
      final stockage = StockageMemoire()
        ..profil = caissier
        ..jetons = jetonsTest;
      expect(
        await synchroniserEnArrierePlan(
          stockage: stockage,
          base: base,
          api: api,
        ),
        isTrue,
      );
      expect(envoyes, hasLength(1));
      expect(await base.lireMeta('derniere_synchro'), isNotNull);
      expect(
        jsonDecode(jsonEncode(envoyes.single))['type'],
        'client.enregistrer',
      );
    });
  });
}
