import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;

  setUpAll(() => registerFallbackValue(Role.caissier));

  setUp(() {
    api = MockApi();
    stockage = StockageMemoire();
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
  });

  tearDown(() => base.close());

  Future<void> lancer(WidgetTester tester) async {
    tester.view.physicalSize = const Size(
      1080,
      2400,
    ); // proche de l'Infinix Note 11
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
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

  Future<void> lancerConnecte(WidgetTester tester, Role role) async {
    stockage.jetons = jetonsTest;
    when(() => api.moi()).thenAnswer((_) async => profilTest(role));
    await lancer(tester);
  }

  group('SP-13 : l’accueil ne montre que les modules du rôle', () {
    testWidgets('caissier : caisse et dettes, ni employés ni rapports', (
      tester,
    ) async {
      await lancerConnecte(tester, Role.caissier);
      expect(find.text('Alimentation Awa'), findsOneWidget);
      expect(find.text('Awa Traoré · Caissier'), findsOneWidget);
      expect(find.byKey(const ValueKey('module-caisse')), findsOneWidget);
      expect(find.byKey(const ValueKey('module-dettes')), findsOneWidget);
      expect(find.byKey(const ValueKey('module-employes')), findsNothing);
      expect(find.byKey(const ValueKey('module-rapports')), findsNothing);
      expect(find.byKey(const ValueKey('module-catalogue')), findsNothing);
    });

    testWidgets('magasinier : réception, stock et inventaire, pas de caisse', (
      tester,
    ) async {
      await lancerConnecte(tester, Role.magasinier);
      expect(find.byKey(const ValueKey('module-reception')), findsOneWidget);
      expect(find.byKey(const ValueKey('module-inventaire')), findsOneWidget);
      expect(find.byKey(const ValueKey('module-caisse')), findsNothing);
      expect(find.byKey(const ValueKey('module-employes')), findsNothing);
    });

    testWidgets('gérant : tous les modules, dont les employés', (tester) async {
      await lancerConnecte(tester, Role.gerant);
      for (final cle in [
        'caisse',
        'catalogue',
        'stock',
        'depenses',
        'employes',
      ]) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('module-$cle')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.byKey(ValueKey('module-$cle')),
          findsOneWidget,
          reason: cle,
        );
      }
    });
  });

  testWidgets('connexion puis accueil, avec une seule boutique', (
    tester,
  ) async {
    when(
      () => api.connexion(
        telephone: '+22376123456',
        motDePasse: 'Sugu-2027-test',
      ),
    ).thenAnswer(
      (_) async => const ReponseConnexion(
        jetons: jetonsTest,
        utilisateur: utilisateurTest,
        boutiques: [
          Adhesion(
            boutiqueId: 'b1',
            boutiqueNom: 'Alimentation Awa',
            membreId: 'm1',
            role: Role.gerant,
          ),
        ],
      ),
    );
    when(() => api.choisirBoutique('b1')).thenAnswer((_) async => jetonsTest);
    when(() => api.moi()).thenAnswer((_) async => profilTest(Role.gerant));

    await lancer(tester);
    expect(find.text('Se connecter'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), '76 12 34 56');
    await tester.enterText(find.byType(TextFormField).at(1), 'Sugu-2027-test');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('module-employes')), findsOneWidget);
    expect(stockage.profil, isNotNull);
  });

  testWidgets('connexion refusée : le message du serveur est affiché', (
    tester,
  ) async {
    when(
      () => api.connexion(
        telephone: any(named: 'telephone'),
        motDePasse: any(named: 'motDePasse'),
      ),
    ).thenThrow(
      ErreurApi(
        'identifiants_invalides',
        'Numéro ou mot de passe incorrect.',
        statut: 401,
      ),
    );

    await lancer(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '76123456');
    await tester.enterText(find.byType(TextFormField).at(1), 'mauvais');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('Numéro ou mot de passe incorrect.'), findsOneWidget);
  });

  testWidgets('pilote : inscription en attente d’activation manuelle', (
    tester,
  ) async {
    when(
      () => api.inscription(
        telephone: '+22376123456',
        nomComplet: 'Awa Traoré',
        motDePasse: 'Sugu-2027-test',
      ),
    ).thenAnswer(
      (_) async => const ResultatInscription(
        statut: 'en_attente_activation',
        message: 'Votre compte sera activé par l’équipe SuguPredict.',
      ),
    );

    await lancer(tester);
    await tester.tap(find.text('Nouveau gérant ? Créer un compte'));
    await tester.pumpAndSettle();
    final champs = find.byType(TextFormField);
    await tester.enterText(champs.at(0), 'Awa Traoré');
    await tester.enterText(champs.at(1), '76 12 34 56');
    await tester.enterText(champs.at(2), 'Sugu-2027-test');
    await tester.enterText(champs.at(3), 'Sugu-2027-test');
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();

    expect(find.text('Compte créé'), findsOneWidget);
    expect(find.textContaining('va vous appeler'), findsOneWidget);
  });

  testWidgets('gérant : liste des employés et désactivation', (tester) async {
    when(() => api.employes()).thenAnswer(
      (_) async => const [
        Employe(
          id: 'm-gerant',
          telephone: '+22376123456',
          nomComplet: 'Awa Traoré',
          role: Role.gerant,
          actif: true,
          prefixeRecu: 'G1',
        ),
        Employe(
          id: 'c1',
          telephone: '+22365001122',
          nomComplet: 'Moussa Keïta',
          role: Role.caissier,
          actif: true,
          prefixeRecu: 'C1',
        ),
      ],
    );
    when(() => api.modifierEmploye('c1', actif: false)).thenAnswer(
      (_) async => const Employe(
        id: 'c1',
        telephone: '+22365001122',
        nomComplet: 'Moussa Keïta',
        role: Role.caissier,
        actif: false,
        prefixeRecu: 'C1',
      ),
    );

    await lancerConnecte(tester, Role.gerant);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('module-employes')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('module-employes')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('module-employes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('module-employes')));
    await tester.pumpAndSettle();

    expect(find.text('Awa Traoré (vous)'), findsOneWidget);
    expect(find.text('Moussa Keïta'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('employe-c1')));
    await tester.pumpAndSettle();
    verify(() => api.modifierEmploye('c1', actif: false)).called(1);
  });
}
