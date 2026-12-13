import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/app/routeur.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/core/formats.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/rapports.dart';
import 'package:sugupredict/features/scan/scanner.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

Map<String, dynamic> previsionJson({int couverture = 7}) => {
  'jour': '2026-12-13',
  'couverture_jours': couverture,
  'methode': 'Demande : moyenne des ventes.',
  'avertissement': 'Estimation à partir des ventes passées.',
  'produits': [
    {
      'produit': 'p-lait',
      'nom': 'Lait Nido 400 g',
      'unite': 'piece',
      'quantite': '0.000',
      'demande_jour': '2.000',
      'jours_restants': 0,
      'fournisseur': 'Grossiste Diallo',
      'delai_jours': 2,
      'a_commander': '18.000',
      'cout_estime': 36000,
      'statut': 'rupture',
      'confiance': 'normale',
    },
    {
      'produit': 'p-riz',
      'nom': 'Riz 25 kg',
      'unite': 'sac',
      'quantite': '3.000',
      'demande_jour': '1.500',
      'jours_restants': 2,
      'fournisseur': null,
      'delai_jours': 3,
      'a_commander': '12.000',
      'cout_estime': 0,
      'statut': 'urgent',
      'confiance': 'faible',
    },
    {
      'produit': 'p-sucre',
      'nom': 'Sucre',
      'unite': 'piece',
      'quantite': '80.000',
      'demande_jour': '1.000',
      'jours_restants': 80,
      'fournisseur': null,
      'delai_jours': 3,
      'a_commander': '0.000',
      'cout_estime': 0,
      'statut': 'suffisant',
      'confiance': 'normale',
    },
  ],
  'resume': {'a_commander': 2, 'ruptures': 1, 'cout_estime': 36000},
};

/// Sprint 6 : scan du code-barres (SP-25) et prévision « À commander ».
void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;
  final horsLigne = ErreurApi(ErreurApi.codeReseau, 'hors ligne');
  String? codeLu;

  test('prévision : lecture de la réponse du serveur', () {
    final r = Reapprovisionnement.fromJson(previsionJson());
    expect(r.couvertureJours, 7);
    expect(r.nombreACommander, 2);
    expect(r.aCommander.map((p) => p.produitId), ['p-lait', 'p-riz']);
    final riz = r.produits[1];
    expect(riz.quantite, 3000);
    expect(riz.demandeJour, 1500);
    expect(riz.aCommander, 12000);
    expect(riz.fournisseur, isNull);
    expect(riz.confianceFaible, isTrue);
  });

  setUp(() async {
    api = MockApi();
    stockage = StockageMemoire()..jetons = jetonsTest;
    base = baseMemoire();
    codeLu = null;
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
    when(() => api.tableauDeBord(jour: any(named: 'jour')))
        .thenThrow(horsLigne);
    when(() => api.reapprovisionnement(couverture: any(named: 'couverture')))
        .thenAnswer(
          (i) async => Reapprovisionnement.fromJson(
            previsionJson(couverture: i.namedArguments[#couverture] as int),
          ),
        );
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
            codeBarres: const Value('6131234567890'),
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
        retry: (_, _) => null,
        overrides: [
          apiProvider.overrideWithValue(api),
          stockageSessionProvider.overrideWithValue(stockage),
          baseLocaleProvider.overrideWithValue(base),
          lecteurCodeBarresProvider.overrideWithValue((_) async => codeLu),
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

  testWidgets('caisse : le code scanné ajoute le produit au panier', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    await toucher(tester, 'module-caisse');

    codeLu = '6131234567890';
    await toucher(tester, 'scanner-caisse');
    expect(find.textContaining('1 article'), findsOneWidget);
    expect(find.textContaining(formaterFcfa(2500)), findsWidgets);

    codeLu = '0000000000000';
    await toucher(tester, 'scanner-caisse');
    expect(
      find.textContaining('Aucun produit avec le code 0000000000000'),
      findsOneWidget,
    );
    expect(find.textContaining('1 article'), findsOneWidget);

    codeLu = null;
    await toucher(tester, 'scanner-caisse');
    expect(find.textContaining('1 article'), findsOneWidget);
  });

  testWidgets('fiche produit : le scan remplit le code-barres', (tester) async {
    await lancer(tester, Role.gerant);
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push(Routes.nouveauProduit);
    await tester.pumpAndSettle();

    codeLu = '3017620422003';
    await toucher(tester, 'scanner-produit');
    expect(find.text('3017620422003'), findsOneWidget);
    expect(find.textContaining('déjà celui de'), findsNothing);

    codeLu = '6131234567890';
    await toucher(tester, 'scanner-produit');
    expect(find.text('6131234567890'), findsOneWidget);
    expect(
      find.textContaining('Ce code est déjà celui de « Lait Nido 400 g »'),
      findsOneWidget,
    );
  });

  testWidgets('À commander : résumé, couverture, produits suffisants', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-commandes');

    expect(find.text('2 produits à commander'), findsOneWidget);
    expect(find.text('1 en rupture'), findsOneWidget);
    expect(find.text('Coût estimé : ${formaterFcfa(36000)}'), findsOneWidget);
    expect(find.text('Rupture'), findsOneWidget);
    expect(find.text('Urgent'), findsOneWidget);
    expect(find.text('+ 18 piece'), findsOneWidget);
    expect(find.textContaining('estimation fragile'), findsOneWidget);
    expect(find.text('Sucre'), findsNothing);

    await toucher(tester, 'commandes-tout');
    expect(find.text('Sucre'), findsOneWidget);

    await toucher(tester, 'couverture-14');
    verify(() => api.reapprovisionnement(couverture: 14)).called(1);
  });

  testWidgets('À commander : invisible pour le caissier', (tester) async {
    await lancer(tester, Role.caissier);
    expect(find.byKey(const ValueKey('module-commandes')), findsNothing);
  });

  testWidgets('À commander hors ligne : message clair', (tester) async {
    when(() => api.reapprovisionnement(couverture: any(named: 'couverture')))
        .thenThrow(horsLigne);
    await lancer(tester, Role.magasinier);
    await toucher(tester, 'module-commandes');
    expect(
      find.text('Hors ligne : la prévision se calcule sur le serveur.'),
      findsOneWidget,
    );
  });
}
