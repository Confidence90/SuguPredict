import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sugupredict/data/impression/imprimante.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/domain/recu.dart';
import 'package:sugupredict/domain/ticket_escpos.dart';
import 'package:sugupredict/features/recu/boutons_partage.dart';
import 'package:sugupredict/state/donnees.dart';

import 'outils.dart';

class FausseLiaison implements LiaisonImprimante {
  var autorise = true;
  var actif = true;
  ErreurImpression? panne;
  final envois = <(String, List<int>)>[];
  final appareils = const [
    AppareilBluetooth('ZJ-5802LD', '66:02:BD:06:18:7B'),
    AppareilBluetooth('Écouteurs', '11:22:33:44:55:66'),
  ];

  @override
  Future<bool> autorisation() async => autorise;
  @override
  Future<bool> bluetoothActif() async => actif;
  @override
  Future<List<AppareilBluetooth>> appairees() async => appareils;
  @override
  Future<void> envoyer(String adresse, List<int> octets) async {
    if (panne != null) throw panne!;
    envois.add((adresse, octets));
  }
}

final recu = Recu(
  boutique: 'Boutique Kéïta & Fils — Médina Coura',
  numero: 'X1-000042',
  date: DateTime.utc(2026, 12, 13, 10, 41),
  lignes: const [
    LigneRecu(
      libelle: 'Lait Nido 400 g',
      quantite: 2000,
      prixUnitaire: 2500,
      total: 5000,
    ),
    LigneRecu(
      libelle: 'Riz brisé parfumé importé de Thaïlande sac 25 kg',
      quantite: 1500,
      prixUnitaire: 16000,
      total: 24000,
    ),
  ],
  totalBrut: 29000,
  remise: 1000,
  totalNet: 28000,
  paye: 20000,
  modeLibelle: 'Espèces',
  montantCredit: 8000,
  client: 'Awa Traoré',
  caissier: 'Moussa',
);

/// Texte du ticket sans les commandes ESC/POS.
List<String> lignesTexte(List<int> octets) {
  final sansCommandes = <int>[];
  for (var i = 0; i < octets.length; i++) {
    final o = octets[i];
    if (o == 0x1B || o == 0x1D) {
      // ESC @ : 2 octets ; les autres commandes utilisées : 3 octets.
      i += octets[i + 1] == 0x40 ? 1 : 2;
      continue;
    }
    sansCommandes.add(o);
  }
  return ascii.decode(sansCommandes).split('\n');
}

void main() {
  group('ticket ESC/POS 58 mm', () {
    test('ASCII, accents retirés', () {
      expect(enAscii('Kéïta — « Médina » 1 000'), 'Keita - " Medina " 1 000');
      expect(enAscii('漢'), '?');
    });

    test('coupe aux espaces et colonnes calées', () {
      expect(couper('un deux trois', 8), ['un deux', 'trois']);
      expect(couper('abcdefghij', 4), ['abcd', 'efgh', 'ij']);
      expect(deuxColonnes('TOTAL', '28 000'), 'TOTAL${' ' * 21}28 000');
      expect(deuxColonnes('TOTAL', '28 000').length, colonnesTicket);
    });

    test('contenu du reçu, 32 colonnes au plus, octets ASCII seulement', () {
      final octets = ticketEscPos(recu);
      expect(octets.take(2), [0x1B, 0x40]);
      expect(octets.every((o) => o < 0x80), isTrue);
      final lignes = lignesTexte(octets);
      expect(lignes.every((l) => l.length <= colonnesTicket), isTrue);
      // Nom de la boutique en double largeur : 16 caractères par ligne.
      expect(lignes.first.length, lessThanOrEqualTo(16));
      expect(lignes, contains('Recu X1-000042'));
      expect(lignes, contains('13/12/2026 10:41'));
      expect(lignes, contains('Riz brise parfume importe de'));
      expect(lignes, contains(deuxColonnes('  1,5 x 16 000', '24 000')));
      expect(lignes, contains(deuxColonnes('Remise', '-1 000')));
      expect(lignes, contains(deuxColonnes('TOTAL FCFA', '28 000')));
      expect(lignes, contains(deuxColonnes('Paye (Especes)', '20 000')));
      expect(lignes, contains(deuxColonnes('A credit', '8 000')));
      expect(lignes, contains('Client : Awa Traore'));
      expect(lignes, contains('Merci de votre visite !'));
      expect(lignes.any((l) => l.contains('ANNULEE')), isFalse);
    });

    test('vente annulée signalée', () {
      final annule = Recu(
        boutique: 'B',
        numero: 'X1-1',
        date: DateTime.utc(2026),
        lignes: const [],
        totalBrut: 0,
        remise: 0,
        totalNet: 0,
        paye: 0,
        modeLibelle: '',
        annule: true,
      );
      expect(
        lignesTexte(ticketEscPos(annule)),
        contains('*** VENTE ANNULEE ***'),
      );
    });
  });

  group('service d\'impression', () {
    late BaseLocale base;
    late FausseLiaison liaison;
    late ServiceImpression service;

    setUp(() {
      base = baseMemoire();
      liaison = FausseLiaison();
      service = ServiceImpression(base, liaison);
    });
    tearDown(() => base.close());

    test('imprimante choisie gardée sur le téléphone', () async {
      expect(await service.imprimanteChoisie(), isNull);
      await service.choisir(liaison.appareils.first);
      final choisie = await service.imprimanteChoisie();
      expect(choisie!.adresse, '66:02:BD:06:18:7B');
      expect(choisie.nom, 'ZJ-5802LD');
      await service.oublier();
      expect(await service.imprimanteChoisie(), isNull);
    });

    test('Bluetooth refusé ou éteint : message clair, rien envoyé', () async {
      liaison.autorise = false;
      await expectLater(
        service.imprimer(liaison.appareils.first, [1]),
        throwsA(
          isA<ErreurImpression>().having(
            (e) => e.message,
            'message',
            contains('Appareils à proximité'),
          ),
        ),
      );
      liaison
        ..autorise = true
        ..actif = false;
      await expectLater(
        service.imprimantesDisponibles(),
        throwsA(isA<ErreurImpression>()),
      );
      expect(liaison.envois, isEmpty);
    });
  });

  group('bouton Imprimer', () {
    late BaseLocale base;
    late FausseLiaison liaison;

    setUp(() {
      base = baseMemoire();
      liaison = FausseLiaison();
    });
    tearDown(() => base.close());

    Future<void> lancer(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            baseLocaleProvider.overrideWithValue(base),
            liaisonImprimanteProvider.overrideWithValue(liaison),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: BoutonsPartageRecu(recu: recu),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets(
      'première fois : choix de l\'imprimante, puis impression directe',
      (tester) async {
        await lancer(tester);
        await tester.tap(find.byKey(const ValueKey('imprimer-recu')));
        await tester.pumpAndSettle();
        expect(find.text('Choisir l\'imprimante'), findsOneWidget);
        expect(find.text('Écouteurs'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('essai-66:02:BD:06:18:7B')));
        await tester.pumpAndSettle();
        expect(find.text('Page d\'essai envoyée à ZJ-5802LD.'), findsOneWidget);
        expect(
          lignesTexte(liaison.envois.single.$2),
          contains('Page d\'essai'),
        );

        await tester.tap(
          find.byKey(const ValueKey('imprimante-66:02:BD:06:18:7B')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Reçu imprimé.'), findsOneWidget);
        expect(liaison.envois, hasLength(2));
        expect(liaison.envois.last.$1, '66:02:BD:06:18:7B');
        expect(lignesTexte(liaison.envois.last.$2), contains('Recu X1-000042'));

        await tester.tap(find.byKey(const ValueKey('imprimer-recu')));
        await tester.pumpAndSettle();
        expect(find.text('Choisir l\'imprimante'), findsNothing);
        expect(liaison.envois, hasLength(3));
      },
    );

    testWidgets('imprimante éteinte : message et changement possible', (
      tester,
    ) async {
      await ServiceImpression(base, liaison).choisir(liaison.appareils.last);
      liaison.panne = const ErreurImpression("L'imprimante ne répond pas.");
      await lancer(tester);
      await tester.tap(find.byKey(const ValueKey('imprimer-recu')));
      await tester.pumpAndSettle();
      expect(find.text("L'imprimante ne répond pas."), findsOneWidget);

      liaison.panne = null;
      await tester.tap(find.text("Changer d'imprimante"));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('imprimante-66:02:BD:06:18:7B')),
      );
      await tester.pumpAndSettle();
      expect(liaison.envois.single.$1, '66:02:BD:06:18:7B');
      expect(find.text('Reçu imprimé.'), findsOneWidget);
    });

    testWidgets('Bluetooth éteint : message dans le choix', (tester) async {
      liaison.actif = false;
      await lancer(tester);
      await tester.tap(find.byKey(const ValueKey('imprimer-recu')));
      await tester.pumpAndSettle();
      expect(
        find.text('Le Bluetooth est éteint. Allumez-le puis réessayez.'),
        findsOneWidget,
      );
    });
  });
}
