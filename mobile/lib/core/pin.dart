import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Empreinte locale du code PIN (PBKDF2-HMAC-SHA256), pour vérifier le PIN sans réseau.
/// Le PIN lui-même n'est jamais conservé.
abstract final class EmpreintePin {
  static const iterations = 20000;

  static String calculer(String pin, {List<int>? sel}) {
    final s =
        sel ?? List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final cle = _pbkdf2(utf8.encode(pin), s, iterations, 32);
    return 'pbkdf2_sha256\$$iterations\$${base64Url.encode(s)}\$${base64Url.encode(cle)}';
  }

  static bool verifier(String pin, String empreinte) {
    final parties = empreinte.split(r'$');
    if (parties.length != 4 || parties[0] != 'pbkdf2_sha256') return false;
    final n = int.tryParse(parties[1]);
    if (n == null) return false;
    final sel = base64Url.decode(parties[2]);
    final attendu = base64Url.decode(parties[3]);
    final obtenu = _pbkdf2(utf8.encode(pin), sel, n, attendu.length);
    var difference = 0;
    for (var i = 0; i < attendu.length; i++) {
      difference |= attendu[i] ^ obtenu[i];
    }
    return difference == 0;
  }

  /// Même règle que le serveur : 4 chiffres, ni répétés (0000) ni qui se suivent (1234, 4321).
  static String? valider(String pin) {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      return 'Le code PIN compte 4 chiffres.';
    }
    final c = pin.codeUnits;
    final ecarts = {for (var i = 1; i < 4; i++) c[i] - c[i - 1]};
    if (c.toSet().length == 1 ||
        (ecarts.length == 1 && ecarts.first.abs() == 1)) {
      return 'Code trop facile à deviner (0000, 1234…).';
    }
    return null;
  }

  static Uint8List _pbkdf2(
    List<int> mdp,
    List<int> sel,
    int iterations,
    int longueur,
  ) {
    final hmac = Hmac(sha256, mdp);
    final resultat = BytesBuilder();
    for (var bloc = 1; resultat.length < longueur; bloc++) {
      var u = hmac.convert([
        ...sel,
        (bloc >> 24) & 0xff,
        (bloc >> 16) & 0xff,
        (bloc >> 8) & 0xff,
        bloc & 0xff,
      ]).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      resultat.add(t);
    }
    return Uint8List.fromList(resultat.toBytes().sublist(0, longueur));
  }
}
