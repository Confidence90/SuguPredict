import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/core/formats.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;

  setUp(() async {
    api = MockApi();
    stockage = StockageMemoire()..jetons = jetonsTest;
    base = baseMemoire();
    when(
      () => api.enregistrerAppareil(
        id: any(named: 'id'),
        modele: any(named: 'modele'),
        versionApp: any(named: 'versionApp'),
      ),
    ).thenAnswer((_) async {});
    when(() => api.tirer(any(), limite: any(named: 'limite'))).thenAnswer(
      (_) async => {'changements': [], 'seq_max': 0, 'encore': false},
    );
    when(() => api.pousser(any(), any())).thenAnswer((inv) async {
      final ops = inv.positionalArguments[1] as List<Map<String, dynamic>>;
      return {
        'resultats': [
          for (final op in ops) {'op_id': op['op_id'], 'statut': 'appliquee'},
        ],
      };
    });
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
            stock: const Value(10000),
          ),
        );
    await base
        .into(base.produits)
        .insert(
          ProduitsCompanion.insert(
            id: 'p-sucre',
            nom: 'Sucre',
            nomRecherche: 'sucre',
            uniteId: 'u-piece',
            prixVente: 600,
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

  testWidgets('caissier : recherche, panier, espèces, reçu', (tester) async {
    await lancer(tester, Role.caissier);
    await tester.ensureVisible(find.byKey(const ValueKey('module-caisse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module-caisse')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('recherche')), 'la');
    await tester.pumpAndSettle();
    expect(find.text('Lait Nido 400 g'), findsOneWidget);
    expect(find.text('Sucre'), findsNothing);

    await tester.tap(find.text('Lait Nido 400 g'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sucre'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 articles'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('voir-panier')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('plus-p-lait')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('total-panier'))).data,
      formaterFcfa(5600),
    );

    await tester.tap(find.byKey(const ValueKey('encaisser')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('montant-recu')), '10000');
    await tester.pumpAndSettle();
    expect(find.text('À rendre : ${formaterFcfa(4400)}'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('valider-vente')));
    await tester.pumpAndSettle();
    expect(find.text('Reçu X1-000001'), findsOneWidget);
    expect(find.text('Vente enregistrée.'), findsOneWidget);
    expect((await base.produit('p-lait'))!.stock, 8000);

    await tester.tap(find.byKey(const ValueKey('nouvelle-vente')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recherche')), findsOneWidget);
    expect(find.byKey(const ValueKey('voir-panier')), findsNothing);
  });

  testWidgets('mobile money : libellé « déclaré » et avertissement', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    await tester.ensureVisible(find.byKey(const ValueKey('module-caisse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module-caisse')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sucre'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('voir-panier')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('encaisser')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mobile money (déclaré)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paiement déclaré'), findsOneWidget);
  });

  testWidgets('gérant : le catalogue liste les produits et ouvre la fiche', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    await tester.ensureVisible(find.byKey(const ValueKey('module-catalogue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module-catalogue')));
    await tester.pumpAndSettle();
    expect(find.text('Lait Nido 400 g'), findsOneWidget);
    expect(find.text('Stock : 10 pièce'), findsOneWidget);
    expect(find.text('Stock : 0 pièce'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ajouter-produit')));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau produit'), findsOneWidget);
    expect(find.byKey(const ValueKey('champ-stock-initial')), findsOneWidget);
  });

  testWidgets('caissier : pas d’accès au catalogue par lien direct', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    expect(find.byKey(const ValueKey('module-catalogue')), findsNothing);
  });

  testWidgets('verrouillage : l’écran PIN recouvre l’application', (
    tester,
  ) async {
    stockage.pins['m-caissier'] = 'pbkdf2_sha256\$1\$AAAA\$AAAA';
    await lancer(tester, Role.caissier);
    expect(find.byKey(const ValueKey('bandeau-pin')), findsNothing);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verrouiller maintenant'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ecran-verrou')), findsOneWidget);
    for (final c in '0001'.split('')) {
      await tester.tap(find.byKey(ValueKey('touche-$c')));
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Code incorrect'), findsOneWidget);
  });
}
