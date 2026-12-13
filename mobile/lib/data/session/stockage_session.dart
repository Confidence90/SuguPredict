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

  /// Empreinte du PIN (jamais le PIN) du membre connecté sur ce téléphone (SP-14).
  Future<String?> lirePin(String membreId);
  Future<void> ecrirePin(String membreId, String? empreinte);

  /// Efface la session et le PIN : il faudra se reconnecter avec le mot de passe.
  Future<void> effacer();
}

class StockageSecurise implements StockageSession {
  StockageSecurise([FlutterSecureStorage? stockage])
    : _stockage = stockage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _stockage;
  static const _cleJetons = 'jetons';
  static const _cleProfil = 'profil';
  static const _clePin = 'pin';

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
  Future<String?> lirePin(String membreId) async {
    final json = await _lire(_clePin);
    return json != null && json['membre'] == membreId
        ? json['empreinte'] as String?
        : null;
  }

  @override
  Future<void> ecrirePin(String membreId, String? empreinte) =>
      empreinte == null
      ? _stockage.delete(key: _clePin)
      : _stockage.write(
          key: _clePin,
          value: jsonEncode({'membre': membreId, 'empreinte': empreinte}),
        );

  @override
  Future<void> effacer() async {
    await _stockage.delete(key: _cleJetons);
    await _stockage.delete(key: _cleProfil);
    await _stockage.delete(key: _clePin);
  }
}

/// Stockage en mémoire, pour les tests.
class StockageMemoire implements StockageSession {
  Jetons? jetons;
  Profil? profil;
  final pins = <String, String>{};

  @override
  Future<Jetons?> lireJetons() async => jetons;

  @override
  Future<void> ecrireJetons(Jetons valeur) async => jetons = valeur;

  @override
  Future<Profil?> lireProfil() async => profil;

  @override
  Future<void> ecrireProfil(Profil valeur) async => profil = valeur;

  @override
  Future<String?> lirePin(String membreId) async => pins[membreId];

  @override
  Future<void> ecrirePin(String membreId, String? empreinte) async =>
      empreinte == null ? pins.remove(membreId) : pins[membreId] = empreinte;

  @override
  Future<void> effacer() async {
    jetons = null;
    profil = null;
    pins.clear();
  }
}
