import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/app/app.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/core/formats.dart';
import 'package:sugupredict/core/pin.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

/// Écrans du sprint 3, sans réseau : tout reste dans la file d'opérations du téléphone.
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
    when(
      () => api.ventes(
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
            stock: const Value(10000),
          ),
        );
    await base
        .into(base.membres)
        .insert(
          MembresCompanion.insert(
            id: 'g1',
            nom: 'Awa Traoré',
            role: 'gerant',
            prefixeRecu: 'G1',
            pinEmpreinte: Value(EmpreintePin.calculer('4826')),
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

  Future<void> taperPin(WidgetTester tester, String pin) async {
    for (final c in pin.split('')) {
      await tester.tap(find.byKey(ValueKey('touche-$c')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> allerEncaissement(WidgetTester tester) async {
    await toucher(tester, 'module-caisse');
    await tester.tap(find.text('Lait Nido 400 g'));
    await tester.pumpAndSettle();
    await toucher(tester, 'voir-panier');
    await toucher(tester, 'encaisser');
  }

  Future<Map<String, dynamic>> derniere(String type) async {
    final ops = await (base.select(
      base.operations,
    )..where((o) => o.type.equals(type))).get();
    return jsonDecode(ops.last.payload) as Map<String, dynamic>;
  }

  testWidgets('caissier : remise au-delà du plafond avec le PIN du gérant', (
    tester,
  ) async {
    await lancer(tester, Role.caissier);
    await allerEncaissement(tester);

    await toucher(tester, 'bouton-remise');
    await tester.enterText(find.byKey(const ValueKey('champ-remise')), '500');
    await toucher(tester, 'valider-remise');
    // Plafond de la boutique test : 0 % → le gérant doit autoriser.
    expect(find.text('Remise au-delà du plafond'), findsOneWidget);
    await taperPin(tester, '1357');
    expect(find.byKey(const ValueKey('pin-gerant-erreur')), findsOneWidget);
    await taperPin(tester, '4826');
    expect(find.text('Autorisée par le gérant'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('a-payer'))).data,
      formaterFcfa(2000),
    );

    await toucher(tester, 'valider-vente');
    expect(find.text('Reçu X1-000001'), findsOneWidget);
    expect(find.byKey(const ValueKey('partager-pdf')), findsOneWidget);
    expect(find.byKey(const ValueKey('partager-texte')), findsOneWidget);
    final p = await derniere('vente.enregistrer');
    expect(p['remise'], 500);
    expect(p['remise_autorisee_par'], 'g1');
  });

  testWidgets('caissier : vente à crédit à un nouveau client', (tester) async {
    await lancer(tester, Role.caissier);
    await allerEncaissement(tester);

    await toucher(tester, 'switch-credit');
    await toucher(tester, 'choisir-client');
    await tester.tap(find.byKey(const ValueKey('nouveau-client')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('client-nom')), 'Moussa');
    await tester.tap(find.byKey(const ValueKey('client-enregistrer')));
    await tester.pumpAndSettle();
    expect(find.text('Moussa'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('acompte')), '1000');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('À crédit : ${formaterFcfa(1500)}'),
      findsOneWidget,
    );
    await toucher(tester, 'valider-vente');

    final p = await derniere('vente.enregistrer');
    expect(p['montant_credit'], 1500);
    expect(p['reglements'].single['montant'], 1000);
    final client = await base.select(base.clients).getSingle();
    expect(client.nom, 'Moussa');
    expect(client.solde, 1500);
    expect(p['client_id'], client.id);
  });

  testWidgets('gérant hors ligne : historique du téléphone et annulation', (
    tester,
  ) async {
    await lancer(tester, Role.gerant);
    await allerEncaissement(tester);
    await toucher(tester, 'valider-vente');
    await tester.tap(find.text("Retour à l'accueil"));
    await tester.pumpAndSettle();

    await toucher(tester, 'module-ventes');
    expect(find.byKey(const ValueKey('historique-hors-ligne')), findsOneWidget);
    expect(find.textContaining('X1-000001'), findsOneWidget);
    expect(find.textContaining("en attente d'envoi"), findsOneWidget);

    await tester.tap(find.textContaining('X1-000001'));
    await tester.pumpAndSettle();
    await toucher(tester, 'annuler-vente');
    await tester.enterText(
      find.byKey(const ValueKey('motif-annulation')),
      'Erreur de saisie',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmer-annulation')));
    await tester.pumpAndSettle();
    final p = await derniere('vente.annuler');
    expect(p['motif'], 'Erreur de saisie');
  });

  testWidgets('magasinier : réception avec nouveau fournisseur', (
    tester,
  ) async {
    await lancer(tester, Role.magasinier);
    await toucher(tester, 'module-reception');

    await toucher(tester, 'nouveau-fournisseur');
    await tester.enterText(
      find.byKey(const ValueKey('dialogue-texte')),
      'Grossiste Diallo',
    );
    await tester.tap(find.byKey(const ValueKey('dialogue-valider')));
    await tester.pumpAndSettle();
    expect(find.text('Grossiste Diallo'), findsOneWidget);

    await toucher(tester, 'ajouter-ligne-reception');
    await tester.tap(find.byKey(const ValueKey('choix-p-lait')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('dialogue-texte')), '12');
    await tester.tap(find.byKey(const ValueKey('dialogue-valider')));
    await tester.pumpAndSettle();
    // Prix d'achat proposé : le coût moyen actuel.
    expect(find.text('2000'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dialogue-texte')),
      '1800',
    );
    await tester.tap(find.byKey(const ValueKey('dialogue-valider')));
    await tester.pumpAndSettle();
    expect(
      find.text('Total des achats : ${formaterFcfa(21600)}'),
      findsOneWidget,
    );

    await toucher(tester, 'valider-reception');
    expect((await base.produit('p-lait'))!.stock, 22000);
    final p = await derniere('reception.enregistrer');
    final f = await base.select(base.fournisseurs).getSingle();
    expect(p['fournisseur_id'], f.id);
    expect(p['lignes'].single['prix_achat_unitaire'], 1800);
  });
}
