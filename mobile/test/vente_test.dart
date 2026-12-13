import 'dart:convert';

import 'package:drift/drift.dart' show Value;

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

const membre = Membre(id: 'm1', role: Role.caissier, prefixeRecu: 'C2');

void main() {
  late BaseLocale base;
  late MockApi api;
  late ServiceVente service;

  setUp(() async {
    base = baseMemoire();
    api = MockApi();
    service = ServiceVente(
      base,
      ServiceSynchro(base, api),
      horloge: () => DateTime.utc(2027, 2, 3, 10, 41),
    );
    for (final (id, stock) in [('lait', 10000), ('riz', 50000)]) {
      await base
          .into(base.produits)
          .insert(
            ProduitsCompanion.insert(
              id: id,
              nom: id,
              nomRecherche: id,
              uniteId: 'u',
              prixVente: 600,
              stock: Value(stock),
            ),
          );
    }
  });

  tearDown(() => base.close());

  const panier = Panier([
    LignePanier(
      produitId: 'lait',
      nom: 'Lait',
      prixUnitaire: 600,
      quantite: 2000,
      decimale: false,
    ),
    LignePanier(
      produitId: 'riz',
      nom: 'Riz',
      prixUnitaire: 475,
      quantite: 1500,
      decimale: true,
    ),
  ]);

  void reponseServeur(String statut, {String? motif}) {
    when(() => api.pousser(any(), any())).thenAnswer((inv) async {
      final ops = inv.positionalArguments[1] as List<Map<String, dynamic>>;
      return {
        'resultats': [
          for (final op in ops)
            {'op_id': op['op_id'], 'statut': statut, 'motif': ?motif},
        ],
      };
    });
  }

  test(
    'vente envoyée : numéro, total arrondi, stock local, monnaie rendue',
    () async {
      reponseServeur('appliquee');
      final r = await service.encaisser(
        membre: membre,
        panier: panier,
        mode: ModeReglement.especes,
        montantRecu: 2000,
      );
      expect(r.numero, 'C2-000001');
      expect(r.total, 1200 + 713);
      expect(r.rendu, 2000 - 1913);
      expect(r.etat, EtatEnvoi.appliquee);
      expect((await base.produit('lait'))!.stock, 8000);
      expect((await base.produit('riz'))!.stock, 48500);

      final op = (await base.select(base.operations).get()).single;
      final payload = jsonDecode(op.payload) as Map<String, dynamic>;
      expect(op.type, 'vente.enregistrer');
      expect(op.occurredAt.toUtc(), DateTime.utc(2027, 2, 3, 10, 41));
      expect(payload['lignes'][1]['quantite'], '1.500');
      expect(payload['reglements'].single, containsPair('montant', 1913));
      expect(payload['reglements'].single, containsPair('mode', 'especes'));
      expect(payload['montant_credit'], 0);
    },
  );

  test('les numéros se suivent', () async {
    reponseServeur('appliquee');
    await service.encaisser(
      membre: membre,
      panier: panier,
      mode: ModeReglement.especes,
    );
    final r = await service.encaisser(
      membre: membre,
      panier: panier,
      mode: ModeReglement.mobileMoney,
      reference: 'OM 1',
    );
    expect(r.numero, 'C2-000002');
    final payload = jsonDecode(
      (await base.select(base.operations).get()).last.payload,
    ) as Map;
    expect(payload['reglements'].single['mode'], 'mobile_money_declare');
    expect(payload['reglements'].single['reference'], 'OM 1');
  });

  test('sans réseau : vente gardée en attente, rien n’est perdu', () async {
    when(() => api.pousser(any(), any()))
        .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
    final r = await service.encaisser(
      membre: membre,
      panier: panier,
      mode: ModeReglement.especes,
    );
    expect(r.etat, EtatEnvoi.enAttente);
    expect(await base.nombreEnAttente().first, 1);
    expect((await base.produit('lait'))!.stock, 8000);
  });

  test('refusée par le serveur : motif rapporté', () async {
    reponseServeur('rejetee', motif: 'permission_refusee');
    final r = await service.encaisser(
      membre: membre,
      panier: panier,
      mode: ModeReglement.autre,
    );
    expect(r.etat, EtatEnvoi.rejetee);
    expect(r.motif, 'permission_refusee');
  });

  test(
    'montant reçu insuffisant ou panier vide : refusé avant toute écriture',
    () async {
      await expectLater(
        service.encaisser(
          membre: membre,
          panier: panier,
          mode: ModeReglement.especes,
          montantRecu: 1000,
        ),
        throwsArgumentError,
      );
      await expectLater(
        service.encaisser(
          membre: membre,
          panier: const Panier(),
          mode: ModeReglement.especes,
        ),
        throwsArgumentError,
      );
      expect(await base.select(base.operations).get(), isEmpty);
      expect(await base.lireMeta('compteur_C2'), isNull);
    },
  );
}
