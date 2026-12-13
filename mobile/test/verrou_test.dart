import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/etat_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/state/donnees.dart';
import 'package:sugupredict/state/fournisseurs.dart';
import 'package:sugupredict/state/session.dart';
import 'package:sugupredict/state/verrou.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

void main() {
  late MockApi api;
  late StockageMemoire stockage;
  late BaseLocale base;
  late ProviderContainer c;
  var maintenant = DateTime(2027, 2, 3, 10);

  Future<void> attendre() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  setUp(() async {
    api = MockApi();
    stockage = StockageMemoire()..jetons = jetonsTest;
    base = baseMemoire();
    when(() => api.moi()).thenAnswer((_) async => profilTest(Role.caissier));
    when(() => api.definirPin(any())).thenAnswer((_) async {});
    when(() => api.deconnexion(any())).thenAnswer((_) async {});
    c = ProviderContainer.test(
      overrides: [
        apiProvider.overrideWithValue(api),
        stockageSessionProvider.overrideWithValue(stockage),
        baseLocaleProvider.overrideWithValue(base),
      ],
    );
    c.read(sessionProvider);
    c.read(verrouProvider.notifier).horloge = () => maintenant;
    await attendre();
    expect(c.read(sessionProvider), isA<MembreConnecte>());
  });

  tearDown(() => base.close());

  VerrouNotifier verrou() => c.read(verrouProvider.notifier);

  test('sans PIN : jamais verrouillé', () {
    maintenant = maintenant.add(const Duration(hours: 1));
    verrou().verifierInactivite();
    expect(c.read(verrouProvider).verrouille, isFalse);
  });

  test(
    'PIN défini : envoyé au serveur, empreinte gardée sur le téléphone',
    () async {
      expect(await verrou().definirPin('4826'), isTrue);
      verify(() => api.definirPin('4826')).called(1);
      expect(stockage.pins['m-caissier'], startsWith('pbkdf2_sha256\$'));
      expect(c.read(verrouProvider).pinDefini, isTrue);
    },
  );

  test('PIN défini hors ligne : gardé sur le téléphone', () async {
    when(() => api.definirPin(any()))
        .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
    expect(await verrou().definirPin('4826'), isFalse);
    expect(c.read(verrouProvider).pinDefini, isTrue);
  });

  test('PIN trop simple refusé', () async {
    await expectLater(verrou().definirPin('1234'), throwsArgumentError);
  });

  test('verrouillage après le délai réglé, puis déverrouillage', () async {
    await verrou().definirPin('4826');
    await verrou().changerDelai(2);
    maintenant = maintenant.add(const Duration(minutes: 1));
    verrou().verifierInactivite();
    expect(c.read(verrouProvider).verrouille, isFalse);
    verrou().activite();
    maintenant = maintenant.add(const Duration(minutes: 2));
    verrou().verifierInactivite();
    expect(c.read(verrouProvider).verrouille, isTrue);

    expect(await verrou().deverrouiller('1111'), isFalse);
    expect(c.read(verrouProvider).echecs, 1);
    expect(await verrou().deverrouiller('4826'), isTrue);
    expect(c.read(verrouProvider).verrouille, isFalse);
    expect(c.read(verrouProvider).echecs, 0);
    expect(await base.lireMeta('delai_verrou'), '2');
  });

  test('5 essais ratés : session fermée, PIN effacé', () async {
    await verrou().definirPin('4826');
    verrou().verrouiller();
    for (var i = 0; i < VerrouNotifier.essaisMax; i++) {
      await verrou().deverrouiller('0001');
    }
    await attendre();
    expect(c.read(sessionProvider), isA<Deconnecte>());
    expect(stockage.pins, isEmpty);
    expect(stockage.jetons, isNull);
  });
}
