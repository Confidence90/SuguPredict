import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/modeles.dart';

/// Conserve les jetons et le dernier profil connu sur le téléphone.
///
/// Le profil en cache permet d'ouvrir l'application sans réseau (principe « hors ligne
/// d'abord », docs/conception/01-architecture.md).
abstract class StockageSession {
  Future<Jetons?> lireJetons();
  Future<void> ecrireJetons(Jetons jetons);
  Future<Profil?> lireProfil();
  Future<void> ecrireProfil(Profil profil);
  Future<void> effacer();
}

class StockageSecurise implements StockageSession {
  StockageSecurise([FlutterSecureStorage? stockage])
    : _stockage = stockage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _stockage;
  static const _cleJetons = 'jetons';
  static const _cleProfil = 'profil';

  Future<Map<String, dynamic>?> _lire(String cle) async {
    final texte = await _stockage.read(key: cle);
    if (texte == null) return null;
    try {
      return jsonDecode(texte) as Map<String, dynamic>;
    } on FormatException {
      await _stockage.delete(key: cle);
      return null;
    }
  }

  @override
  Future<Jetons?> lireJetons() async {
    final json = await _lire(_cleJetons);
    return json == null ? null : Jetons.fromJson(json);
  }

  @override
  Future<void> ecrireJetons(Jetons jetons) =>
      _stockage.write(key: _cleJetons, value: jsonEncode(jetons.toJson()));

  @override
  Future<Profil?> lireProfil() async {
    final json = await _lire(_cleProfil);
    return json == null ? null : Profil.fromJson(json);
  }

  @override
  Future<void> ecrireProfil(Profil profil) =>
      _stockage.write(key: _cleProfil, value: jsonEncode(profil.toJson()));

  @override
  Future<void> effacer() async {
    await _stockage.delete(key: _cleJetons);
    await _stockage.delete(key: _cleProfil);
  }
}

/// Stockage en mémoire, pour les tests.
class StockageMemoire implements StockageSession {
  Jetons? jetons;
  Profil? profil;

  @override
  Future<Jetons?> lireJetons() async => jetons;

  @override
  Future<void> ecrireJetons(Jetons valeur) async => jetons = valeur;

  @override
  Future<Profil?> lireProfil() async => profil;

  @override
  Future<void> ecrireProfil(Profil valeur) async => profil = valeur;

  @override
  Future<void> effacer() async {
    jetons = null;
    profil = null;
  }
}
