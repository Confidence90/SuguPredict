import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/core/formats.dart';

void main() {
  group('formaterFcfa', () {
    const nbsp = ' ';
    test('groupe les milliers avec une espace insécable', () {
      expect(formaterFcfa(0), '0${nbsp}FCFA');
      expect(formaterFcfa(600), '600${nbsp}FCFA');
      expect(formaterFcfa(12500), '12${nbsp}500${nbsp}FCFA');
      expect(formaterFcfa(1250000), '1${nbsp}250${nbsp}000${nbsp}FCFA');
      expect(formaterFcfa(-32000), '-32${nbsp}000${nbsp}FCFA');
    });
  });

  test('dates au format malien, heure de Bamako (UTC)', () {
    final date = DateTime.utc(2027, 2, 3, 10, 41);
    expect(formaterDateHeure(date), '03/02/2027 10:41');
    expect(formaterDate(date), '03/02/2027');
  });

  group('normaliserTelephone (même règle que le serveur)', () {
    for (final (saisie, attendu) in [
      ('76 12 34 56', '+22376123456'),
      ('76123456', '+22376123456'),
      ('+223 76 12 34 56', '+22376123456'),
      ('0022376123456', '+22376123456'),
      ('+33 6 12 34 56 78', '+33612345678'),
    ]) {
      test(saisie, () => expect(normaliserTelephone(saisie), attendu));
    }
    for (final invalide in ['', '123', 'abcdefgh', '+0123456789']) {
      test(
        'refuse « $invalide »',
        () => expect(normaliserTelephone(invalide), isNull),
      );
    }
  });
}
