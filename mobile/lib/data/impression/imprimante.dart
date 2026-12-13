import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import '../../state/donnees.dart';
import '../local/base_locale.dart';

class AppareilBluetooth {
  const AppareilBluetooth(this.nom, this.adresse);

  final String nom;
  final String adresse;
}

/// Refus lisible par le commerçant.
class ErreurImpression implements Exception {
  const ErreurImpression(this.message);

  final String message;

  @override
  String toString() => message;
}

/// SP-36 — Liaison avec l'imprimante. Remplacée dans les tests.
abstract class LiaisonImprimante {
  /// Demande l'autorisation Bluetooth (Android 12 et plus) ; true si accordée.
  Future<bool> autorisation();
  Future<bool> bluetoothActif();
  Future<List<AppareilBluetooth>> appairees();

  /// Se connecte au besoin à [adresse] et envoie [octets]. Lève [ErreurImpression].
  Future<void> envoyer(String adresse, List<int> octets);
}

/// Bluetooth classique (profil série), celui des imprimantes Zjiang.
class LiaisonBluetooth implements LiaisonImprimante {
  String? _connectee;

  @override
  Future<bool> autorisation() =>
      PrintBluetoothThermal.isPermissionBluetoothGranted;

  @override
  Future<bool> bluetoothActif() => PrintBluetoothThermal.bluetoothEnabled;

  @override
  Future<List<AppareilBluetooth>> appairees() async => [
    for (final a in await PrintBluetoothThermal.pairedBluetooths)
      AppareilBluetooth(a.name, a.macAdress),
  ];

  @override
  Future<void> envoyer(String adresse, List<int> octets) async {
    var connectee =
        _connectee == adresse && await PrintBluetoothThermal.connectionStatus;
    if (!connectee) {
      if (_connectee != null) await PrintBluetoothThermal.disconnect;
      _connectee = null;
      connectee = await PrintBluetoothThermal.connect(
        macPrinterAddress: adresse,
      );
      if (!connectee) {
        throw const ErreurImpression(
          "L'imprimante ne répond pas. Vérifiez qu'elle est allumée, chargée et à moins de "
          '10 mètres.',
        );
      }
      _connectee = adresse;
    }
    if (!await PrintBluetoothThermal.writeBytes(octets)) {
      _connectee = null;
      throw const ErreurImpression(
        "Envoi interrompu. Rallumez l'imprimante puis réessayez.",
      );
    }
  }
}

final liaisonImprimanteProvider = Provider<LiaisonImprimante>(
  (ref) => LiaisonBluetooth(),
);

const _cleAdresse = 'imprimante_adresse';
const _cleNom = 'imprimante_nom';

/// L'imprimante choisie est propre au téléphone (table meta de la base locale).
class ServiceImpression {
  ServiceImpression(this._base, this._liaison);

  final BaseLocale _base;
  final LiaisonImprimante _liaison;

  Future<AppareilBluetooth?> imprimanteChoisie() async {
    final adresse = await _base.lireMeta(_cleAdresse);
    if (adresse == null || adresse.isEmpty) return null;
    return AppareilBluetooth(await _base.lireMeta(_cleNom) ?? adresse, adresse);
  }

  Future<void> choisir(AppareilBluetooth a) async {
    await _base.ecrireMeta(_cleAdresse, a.adresse);
    await _base.ecrireMeta(_cleNom, a.nom);
  }

  Future<void> oublier() => _base.ecrireMeta(_cleAdresse, '');

  /// Imprimantes appairées au téléphone. Lève [ErreurImpression] si le Bluetooth est
  /// refusé ou éteint.
  Future<List<AppareilBluetooth>> imprimantesDisponibles() async {
    await _pret();
    return _liaison.appairees();
  }

  Future<void> imprimer(AppareilBluetooth imprimante, List<int> octets) async {
    await _pret();
    await _liaison.envoyer(imprimante.adresse, octets);
  }

  Future<void> _pret() async {
    if (!await _liaison.autorisation()) {
      throw const ErreurImpression(
        "L'accès au Bluetooth est refusé. Autorisez « Appareils à proximité » pour "
        'SuguPredict dans les réglages du téléphone.',
      );
    }
    if (!await _liaison.bluetoothActif()) {
      throw const ErreurImpression(
        'Le Bluetooth est éteint. Allumez-le puis réessayez.',
      );
    }
  }
}

final serviceImpressionProvider = Provider<ServiceImpression>(
  (ref) => ServiceImpression(
    ref.watch(baseLocaleProvider),
    ref.watch(liaisonImprimanteProvider),
  ),
);
