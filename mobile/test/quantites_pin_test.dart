import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/core/pin.dart';
import 'package:sugupredict/core/quantites.dart';
import 'package:sugupredict/data/local/base_locale.dart';

void main() {
  group('quantités en millièmes', () {
    test('lecture des saisies', () {
      expect(lireQuantite('2'), 2000);
      expect(lireQuantite('2,5'), 2500);
      expect(lireQuantite('0.125'), 125);
      expect(lireQuantite('-3.000'), -3000);
      expect(lireQuantite('1.2345'), isNull);
      expect(lireQuantite('abc'), isNull);
      expect(lireQuantite(''), isNull);
    });

    test('format API et affichage', () {
      expect(quantiteApi(2500), '2.500');
      expect(quantiteApi(-1000), '-1.000');
      expect(quantiteApi(5), '0.005');
      expect(formaterQuantite(3000), '3');
      expect(formaterQuantite(2500), '2,5');
      expect(formaterQuantite(-125), '-0,125');
    });

    test(
      'total de ligne arrondi au franc, demi vers le haut, comme le serveur',
      () {
        expect(totalLigne(1500, 475), 713); // 712,5
        expect(totalLigne(3000, 600), 1800);
        expect(totalLigne(333, 100), 33); // 33,3
        expect(totalLigne(335, 100), 34); // 33,5
      },
    );
  });

  group('PIN', () {
    test('empreinte vérifiable, jamais le PIN en clair', () {
      final e = EmpreintePin.calculer('4826');
      expect(e, isNot(contains('4826')));
      expect(EmpreintePin.verifier('4826', e), isTrue);
      expect(EmpreintePin.verifier('4827', e), isFalse);
      expect(EmpreintePin.verifier('4826', 'n_importe_quoi'), isFalse);
    });

    test('même format que Django : une empreinte du serveur se vérifie ici', () {
      // HacheurPin().encode('4826', 'abcdefghijklmnopqrstuv') côté backend.
      const serveur =
          r'pbkdf2_sha256$20000$abcdefghijklmnopqrstuv$J+3dDea5GIFPtw1a/ZRyIPm4MOPXPVjG4j6PE0PmFdk=';
      expect(EmpreintePin.verifier('4826', serveur), isTrue);
      expect(EmpreintePin.verifier('4827', serveur), isFalse);
      expect(
        EmpreintePin.calculer('4826', sel: 'abcdefghijklmnopqrstuv'),
        serveur,
      );
    });

    test('deux empreintes du même PIN diffèrent (sel aléatoire)', () {
      expect(
        EmpreintePin.calculer('4826'),
        isNot(EmpreintePin.calculer('4826')),
      );
    });

    test('mêmes refus que le serveur', () {
      for (final pin in [
        '123',
        '12345',
        'abcd',
        '0000',
        '1234',
        '9876',
        '7777',
      ]) {
        expect(EmpreintePin.valider(pin), isNotNull, reason: pin);
      }
      for (final pin in ['4826', '1243', '0001', '1357']) {
        expect(EmpreintePin.valider(pin), isNull, reason: pin);
      }
    });
  });

  test('recherche normalisée comme le serveur', () {
    expect(normaliserRecherche('  Café   Été '), 'cafe ete');
    expect(normaliserRecherche('HUILE Dinor 1L'), 'huile dinor 1l');
    expect(normaliserRecherche('Bœuf'), 'boeuf');
  });
}
