import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../data/local/base_locale.dart';
import '../data/operations/service_operations.dart';
import '../data/synchro/service_synchro.dart';
import '../data/ventes/service_vente.dart';
import '../domain/etat_session.dart';
import 'fournisseurs.dart';
import 'session.dart';

final baseLocaleProvider = Provider<BaseLocale>((ref) {
  final base = BaseLocale();
  ref.onDispose(base.close);
  return base;
});

final serviceSynchroProvider = Provider<ServiceSynchro>(
  (ref) =>
      ServiceSynchro(ref.watch(baseLocaleProvider), ref.watch(apiProvider)),
);

final serviceVenteProvider = Provider<ServiceVente>(
  (ref) => ServiceVente(
    ref.watch(baseLocaleProvider),
    ref.watch(serviceSynchroProvider),
  ),
);

final serviceOperationsProvider = Provider<ServiceOperations>(
  (ref) => ServiceOperations(ref.watch(baseLocaleProvider)),
);

/// SP-61 — Délais entre deux réessais après un échec réseau : 5 s, 30 s, 2 min, puis 10 min.
Duration delaiReessai(int echecs) => switch (echecs) {
  <= 1 => const Duration(seconds: 5),
  2 => const Duration(seconds: 30),
  3 => const Duration(minutes: 2),
  _ => const Duration(minutes: 10),
};

/// Synchronisation de fond quand tout va bien.
const periodeSynchro = Duration(minutes: 10);

const _cleDerniereSynchro = 'derniere_synchro';

class EtatSynchro {
  const EtatSynchro({
    this.enCours = false,
    this.derniere,
    this.horsLigne = false,
    this.rejetees = 0,
    this.echecs = 0,
    this.prochaine,
  });

  final bool enCours;

  /// Dernière synchronisation réussie, conservée sur le téléphone (SP-64).
  final DateTime? derniere;

  /// La dernière tentative a échoué faute de réseau.
  final bool horsLigne;

  /// Opérations refusées par le serveur lors de la dernière synchronisation.
  final int rejetees;

  /// Échecs réseau consécutifs.
  final int echecs;

  /// Prochain essai programmé.
  final DateTime? prochaine;
}

final synchroProvider = NotifierProvider<SynchroNotifier, EtatSynchro>(
  SynchroNotifier.new,
);

/// Synchronisation automatique (SP-61, SP-62) : à l'ouverture de la boutique, après chaque
/// opération, au retour dans l'application et toutes les 10 minutes ; après un échec réseau,
/// réessais à délai croissant.
class SynchroNotifier extends Notifier<EtatSynchro> {
  Timer? _minuteur;
  AppLifecycleListener? _cycleDeVie;

  @override
  EtatSynchro build() {
    ref.onDispose(() {
      _minuteur?.cancel();
      _cycleDeVie?.dispose();
    });
    _cycleDeVie = AppLifecycleListener(onResume: lancer);
    ref.listen(sessionProvider, (avant, apres) {
      if (apres is MembreConnecte && avant is! MembreConnecte) {
        _restaurer().then((_) => lancer());
      }
      if (apres is! MembreConnecte) _minuteur?.cancel();
    }, fireImmediately: true);
    return const EtatSynchro();
  }

  Future<void> _restaurer() async {
    final texte = await ref
        .read(baseLocaleProvider)
        .lireMeta(_cleDerniereSynchro);
    final derniere = texte == null ? null : DateTime.tryParse(texte);
    if (derniere != null && state.derniere == null) {
      state = EtatSynchro(derniere: derniere.toLocal());
    }
  }

  void _programmer(Duration delai) {
    _minuteur?.cancel();
    _minuteur = Timer(delai, lancer);
  }

  /// Après une opération saisie : envoi immédiat, sans faire remonter d'erreur à l'écran.
  void apresOperation() => unawaited(lancer().then((_) {}, onError: (_) {}));

  Future<void> lancer() async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte || state.enCours) return;
    state = EtatSynchro(
      enCours: true,
      derniere: state.derniere,
      horsLigne: state.horsLigne,
      echecs: state.echecs,
    );
    try {
      final bilan = await ref
          .read(serviceSynchroProvider)
          .synchroniser(session.profil);
      final maintenant = DateTime.now();
      await ref
          .read(baseLocaleProvider)
          .ecrireMeta(
            _cleDerniereSynchro,
            maintenant.toUtc().toIso8601String(),
          );
      final delai = bilan.restantes > 0 ? delaiReessai(1) : periodeSynchro;
      state = EtatSynchro(
        derniere: maintenant,
        rejetees: bilan.rejetees,
        prochaine: maintenant.add(delai),
      );
      _programmer(delai);
    } catch (e) {
      final echecs = state.echecs + 1;
      final delai = delaiReessai(echecs);
      state = EtatSynchro(
        derniere: state.derniere,
        horsLigne: estErreurReseau(e),
        echecs: echecs,
        prochaine: DateTime.now().add(delai),
      );
      _programmer(delai);
      if (!estErreurReseau(e)) rethrow;
    }
  }
}

final nombreEnAttenteProvider = StreamProvider<int>(
  (ref) => ref.watch(baseLocaleProvider).nombreEnAttente(),
);
