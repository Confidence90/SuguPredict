import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/core/config.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/core/formats.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/rapports.dart';
import 'package:sugupredict/features/aide/ecran_aide.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';
import 'sprint5_test.dart' show caisseJson, tableauJson;

class MockApi extends Mock implements ApiSugupredict {}

/// Écrans du sprint 5 : accueil du gérant, tableau de bord, clôture, aide, premiers pas.
void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;
  final horsLigne = ErreurApi(ErreurApi.codeReseau, 'hors ligne');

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
    ).thenThrow(horsLigne);
    when(() => api.tirer(any(), limite: any(named: 'limite')))
        .thenThrow(horsLigne);
    when(() => api.pousser(any(), any())).thenThrow(horsLigne);
    when(() => api.tableauDeBord(jour: any(named: 'jour')))
        .thenAnswer((_) async => TableauDeBord.fromJson(tableauJson()));
    when(() => api.caisse(any()))
        .thenAnswer((_) async => RapportCaisse.fromJson(caisseJson()));
    await base.ecrireMeta('boutique_id', boutiqueTest.id);
  });

  tearDown(() => base.close());

  Future<void> lancer(
    WidgetTester tester,
    Role role, {
    List overrides = const [],
  }) async {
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
          ...overrides.cast(),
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

  String texte(WidgetTester tester, String cle) =>
      tester.widget<Text>(find.byKey(ValueKey(cle))).data!;

  testWidgets('gérant : résumé du jour sur l’accueil, puis tableau de bord', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    expect(texte(tester, 'aujourdhui-ventes'), formaterFcfa(5700));
    expect(texte(tester, 'aujourdhui-benefice'), formaterFcfa(1200));
    expect(texte(tester, 'aujourdhui-dettes'), formaterFcfa(1500));

    await toucher(tester, 'carte-aujourdhui');
    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.textContaining('+50 % / hier'), findsOneWidget);
    expect(find.text('1 produit(s) sous le seuil'), findsOneWidget);
    expect(find.byKey(const ValueKey('colonne-6')), findsOneWidget);
    expect(find.text('5,7 k'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('avertissement')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.text('Estimation de gestion, pas une comptabilité certifiée.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'gérant hors ligne : résumé local, tableau de bord indisponible',
    (tester) async {
      when(() => api.tableauDeBord(jour: any(named: 'jour')))
          .thenThrow(horsLigne);
      await lancer(tester, Role.gerant);
      expect(texte(tester, 'aujourdhui-ventes'), 'Hors ligne');
      await toucher(tester, 'module-rapports');
      expect(find.byKey(const ValueKey('tableau-erreur')), findsOneWidget);
    },
  );

  testWidgets('caissier : ni résumé ni tableau de bord, mais la clôture', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    expect(find.byKey(const ValueKey('carte-aujourdhui')), findsNothing);
    expect(find.byKey(const ValueKey('module-rapports')), findsNothing);
    expect(find.byKey(const ValueKey('premiers-pas')), findsNothing);
    expect(find.byKey(const ValueKey('module-cloture')), findsOneWidget);
    expect(find.byKey(const ValueKey('module-aide')), findsOneWidget);
  });

  testWidgets('caissier : clôture avec un manque, confirmée, mise en file', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    await toucher(tester, 'module-cloture');
    expect(texte(tester, 'solde-theorique'), formaterFcfa(2900));
    expect(
      tester
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(const ValueKey('cloturer')),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const ValueKey('montant-compte')),
      '2800',
    );
    await tester.pumpAndSettle();
    expect(texte(tester, 'ecart'), 'Manque ${formaterFcfa(100)}');
    await tester.enterText(
      find.byKey(const ValueKey('montant-compte')),
      '2900',
    );
    await tester.pumpAndSettle();
    expect(texte(tester, 'ecart'), 'Caisse juste');
    await tester.enterText(
      find.byKey(const ValueKey('montant-compte')),
      '2800',
    );
    await tester.pumpAndSettle();

    await toucher(tester, 'cloturer');
    expect(find.text('Écart de caisse'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirmer-cloture')));
    await tester.pumpAndSettle();
    final op = (await base.select(base.operations).get()).single;
    expect(op.type, 'caisse.cloturer');
    expect((jsonDecode(op.payload) as Map)['montant_compte'], 2800);
    expect(find.text('Clôture enregistrée.'), findsOneWidget);
  });

  testWidgets('clôture hors ligne : le calcul demande du réseau', (
    tester,
  ) async {
    when(() => api.caisse(any())).thenThrow(horsLigne);
    await lancer(tester, Role.caissier);
    await toucher(tester, 'module-cloture');
    expect(find.byKey(const ValueKey('cloture-hors-ligne')), findsOneWidget);
  });

  testWidgets('clôture déjà faite : elle est rappelée avant d’être remplacée', (
    tester,
  ) async {
    when(() => api.caisse(any())).thenAnswer(
      (_) async => RapportCaisse.fromJson(
        caisseJson(
          cloture: {
            'montant_compte': 2800,
            'solde_theorique': 2900,
            'ecart': -100,
            'cloturee_par': 'Awa Traoré',
            'occurred_at': '2026-12-13T19:02:00Z',
            'version': 1,
          },
        ),
      ),
    );
    await lancer(tester, Role.gerant);
    await toucher(tester, 'module-cloture');
    expect(find.byKey(const ValueKey('cloture-existante')), findsOneWidget);
    expect(find.textContaining('par Awa Traoré à 19:02'), findsOneWidget);
  });

  testWidgets('premiers pas : affichés au gérant, masquables', (tester) async {
    await lancer(tester, Role.gerant);
    expect(find.byKey(const ValueKey('premiers-pas')), findsOneWidget);
    expect(find.text('1 étape(s) sur 4'), findsOneWidget);
    expect(find.text('Ajouter 5 produits (0/5)'), findsOneWidget);
    await toucher(tester, 'masquer-premiers-pas');
    expect(find.byKey(const ValueKey('premiers-pas')), findsNothing);
    expect(await base.lireMeta('premiers_pas_masques'), '1');
  });

  testWidgets('aide : WhatsApp avec l’identifiant de la boutique', (
    tester,
  ) async {
    final ouverts = <Uri>[];
    await lancer(tester, Role.caissier);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          stockageSessionProvider.overrideWithValue(stockage),
          baseLocaleProvider.overrideWithValue(base),
        ],
        child: MaterialApp(
          home: EcranAide(
            numeroSupport: '22370000000',
            ouvrir: (lien) async {
              ouverts.add(lien);
              return true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('b1'), findsOneWidget);
    await toucher(tester, 'contacter-support');
    expect(ouverts.single.toString(), startsWith('https://wa.me/22370000000'));
    expect(ouverts.single.queryParameters['text'], contains('b1'));
  });

  testWidgets('aide : le support SuguPredict est configuré par défaut', (
    tester,
  ) async {
    expect(supportWhatsapp, '22390117051');
    await lancer(tester, Role.magasinier);
    await toucher(tester, 'module-aide');
    expect(find.byKey(const ValueKey('support-non-configure')), findsNothing);
    expect(find.byKey(const ValueKey('contacter-support')), findsOneWidget);
  });

  testWidgets('aide sans numéro : bouton désactivé, explication', (
    tester,
  ) async {
    await lancer(tester, Role.magasinier);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiProvider.overrideWithValue(api),
          stockageSessionProvider.overrideWithValue(stockage),
          baseLocaleProvider.overrideWithValue(base),
        ],
        child: const MaterialApp(home: EcranAide(numeroSupport: '')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('support-non-configure')), findsOneWidget);
  });
}
