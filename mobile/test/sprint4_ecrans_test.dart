import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/core/formats.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

/// Écrans du sprint 4, sans réseau.
void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;

  setUp(() async {
    api = MockApi();
    stockage = StockageMemoire()..jetons = jetonsTest;
    base = baseMemoire();
    final horsLigne = ErreurApi(ErreurApi.codeReseau, 'hors ligne');
    when(
      () => api.enregistrerAppareil(
        id: any(named: 'id'),
        modele: any(named: 'modele'),
        versionApp: any(named: 'versionApp'),
      ),
    ).thenThrow(horsLigne);
    when(() => api.tirer(any(), limite: any(named: 'limite')))
        .thenThrow(horsLigne);
    when(() => api.pousser(any(), any())).thenThrow(horsLigne);
    when(() => api.mouvements(any())).thenThrow(horsLigne);
    when(() => api.inventaires()).thenThrow(horsLigne);
    when(() => api.rejets()).thenThrow(horsLigne);
    when(
      () => api.depenses(
        du: any(named: 'du'),
        au: any(named: 'au'),
      ),
    ).thenThrow(horsLigne);
    await base.ecrireMeta('boutique_id', boutiqueTest.id);
    await base
        .into(base.unites)
        .insert(
          UnitesCompanion.insert(
            id: 'u-piece',
            code: 'piece',
            libelle: 'Pièce',
          ),
        );
    await base
        .into(base.produits)
        .insert(
          ProduitsCompanion.insert(
            id: 'p-lait',
            nom: 'Lait Nido 400 g',
            nomRecherche: 'lait nido 400 g',
            uniteId: 'u-piece',
            prixVente: 2500,
            prixAchatMoyen: const Value(2000),
            seuilMinimum: const Value(12000),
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
            detteDepuis: Value(DateTime.utc(2027, 1, 15)),
          ),
        );
  });

  tearDown(() => base.close());

  Future<void> lancer(WidgetTester tester, Role role) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    when(() => api.moi()).thenAnswer((_) async => profilTest(role));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          stockageSessionProvider.overrideWithValue(stockage),
          baseLocaleProvider.overrideWithValue(base),
        ],
        child: const SugupredictApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> toucher(WidgetTester tester, String cle) async {
    final f = find.byKey(ValueKey(cle));
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<List<Operation>> operations(String type) =>
      (base.select(base.operations)..where((o) => o.type.equals(type))).get();

  testWidgets('gérant : stock, alerte de seuil, ajustement hors ligne', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-stock');
    expect(
      find.text('Valeur du stock : ${formaterFcfa(20000)}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('alerte-seuil')), findsOneWidget);

    await toucher(tester, 'stock-p-lait');
    expect(
      find.byKey(const ValueKey('historique-indisponible')),
      findsOneWidget,
    );
    await toucher(tester, 'ajuster-stock');
    await tester.enterText(
      find.byKey(const ValueKey('ajustement-quantite')),
      '2',
    );
    await toucher(tester, 'ajustement-valider');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('quantite-stock'))).data,
      '8 pièce',
    );
    final p =
        jsonDecode((await operations('stock.ajuster')).single.payload) as Map;
    expect((p['quantite'], p['motif']), ('-2.000', 'casse'));
  });

  testWidgets('magasinier : inventaire guidé, reprise puis envoi', (
    tester,
  ) async {
    await lancer(tester, Role.magasinier);
    await toucher(tester, 'module-inventaire');
    await toucher(tester, 'categorie-null');
    await toucher(tester, 'commencer-inventaire');
    expect(find.text('0 / 1 produit(s) compté(s)'), findsOneWidget);

    await toucher(tester, 'compter-p-lait');
    await tester.enterText(find.byKey(const ValueKey('dialogue-texte')), '9');
    await tester.tap(find.byKey(const ValueKey('dialogue-valider')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1 produit(s) compté(s)'), findsOneWidget);
    // Le brouillon est sur le téléphone : il survit à la fermeture de l'écran.
    expect(await base.lireMeta('inventaire_brouillon'), contains('9000'));

    await toucher(tester, 'terminer-inventaire');
    expect(find.text('Total : ${formaterFcfa(-2000)}'), findsOneWidget);
    expect(find.text('Envoyer le comptage'), findsOneWidget);
    await toucher(tester, 'envoyer-inventaire');
    expect((await operations('inventaire.compter')).length, 1);
    expect(await operations('inventaire.valider'), isEmpty);
    expect(find.byKey(const ValueKey('commencer-inventaire')), findsOneWidget);
  });

  testWidgets('gérant : dettes triées et remboursement', (tester) async {
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-dettes');
    expect(find.text('On vous doit ${formaterFcfa(3000)}'), findsOneWidget);
    expect(find.textContaining('doit depuis le 15/01/2027'), findsOneWidget);

    await toucher(tester, 'debiteur-c1');
    await toucher(tester, 'rembourser');
    await tester.enterText(
      find.byKey(const ValueKey('montant-remboursement')),
      '1000',
    );
    await toucher(tester, 'valider-remboursement');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('solde-client'))).data,
      formaterFcfa(2000),
    );
    expect(find.text('Partager le reçu'), findsOneWidget);
  });

  testWidgets('gérant hors ligne : dépense ajoutée, visible en attente', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-depenses');
    expect(find.byKey(const ValueKey('depenses-hors-ligne')), findsOneWidget);
    await toucher(tester, 'ajouter-depense');
    await tester.enterText(
      find.byKey(const ValueKey('depense-montant')),
      '2500',
    );
    await tester.enterText(find.byKey(const ValueKey('depense-note')), 'Taxi');
    await toucher(tester, 'enregistrer-depense');
    expect(find.text('Total : ${formaterFcfa(2500)}'), findsOneWidget);
    expect(find.textContaining("en attente d'envoi"), findsOneWidget);
  });

  testWidgets('gérant hors ligne : opérations refusées de ce téléphone', (
    tester,
  ) async {
    await base
        .into(base.operations)
        .insert(
          OperationsCompanion.insert(
            opId: 'op-1',
            type: 'stock.ajuster',
            membreId: 'm-gerant',
            payload: '{}',
            occurredAt: DateTime.utc(2027, 2, 3, 10, 41),
            etat: const Value('rejetee'),
            motif: const Value('donnees_invalides'),
          ),
        );
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-rejets');
    expect(find.byKey(const ValueKey('rejets-hors-ligne')), findsOneWidget);
    expect(find.text('Ajustement de stock · Données refusées'), findsOneWidget);
  });

  testWidgets('caissier : ni inventaire, ni dépenses, ni rejets', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    for (final cle in ['inventaire', 'depenses', 'rejets']) {
      expect(find.byKey(ValueKey('module-$cle')), findsNothing, reason: cle);
    }
    expect(find.byKey(const ValueKey('module-dettes')), findsOneWidget);
  });
}
