import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/erreurs.dart';
import '../core/pin.dart';
import '../domain/etat_session.dart';
import 'donnees.dart';
import 'fournisseurs.dart';
import 'session.dart';

class EtatVerrou {
  const EtatVerrou({
    this.pinDefini = false,
    this.verrouille = false,
    this.echecs = 0,
    this.delai = const Duration(minutes: 5),
  });

  final bool pinDefini;
  final bool verrouille;
  final int echecs;

  /// Inactivité avant verrouillage, réglable (SP-14).
  final Duration delai;

  EtatVerrou copie({
    bool? pinDefini,
    bool? verrouille,
    int? echecs,
    Duration? delai,
  }) => EtatVerrou(
    pinDefini: pinDefini ?? this.pinDefini,
    verrouille: verrouille ?? this.verrouille,
    echecs: echecs ?? this.echecs,
    delai: delai ?? this.delai,
  );
}

final verrouProvider = NotifierProvider<VerrouNotifier, EtatVerrou>(
  VerrouNotifier.new,
);

/// SP-14 — PIN facultatif à 4 chiffres. Après une inactivité réglable, l'écran se verrouille ;
/// 5 essais ratés ferment la session : il faut alors se reconnecter avec le mot de passe.
class VerrouNotifier extends Notifier<EtatVerrou> {
  static const essaisMax = 5;
  static const delaisPossibles = [1, 2, 5, 10, 15];

  DateTime _derniereActivite = DateTime.now();
  DateTime Function() horloge = DateTime.now;

  @override
  EtatVerrou build() {
    ref.listen(
      sessionProvider,
      (_, session) => _charger(session),
      fireImmediately: true,
    );
    return const EtatVerrou();
  }

  String? get _membreId => switch (ref.read(sessionProvider)) {
    MembreConnecte(:final membre) => membre.id,
    _ => null,
  };

  Future<void> _charger(EtatSession session) async {
    if (session is! MembreConnecte) {
      state = const EtatVerrou();
      return;
    }
    final empreinte = await ref
        .read(stockageSessionProvider)
        .lirePin(session.membre.id);
    final minutes = int.tryParse(
      await ref.read(baseLocaleProvider).lireMeta('delai_verrou') ?? '',
    );
    _derniereActivite = horloge();
    state = EtatVerrou(
      pinDefini: empreinte != null,
      delai: Duration(minutes: minutes ?? 5),
    );
  }

  /// À appeler à chaque interaction de l'utilisateur.
  void activite() {
    if (!state.verrouille) _derniereActivite = horloge();
  }

  /// Verrouille si le PIN est défini et que l'inactivité dépasse le délai.
  void verifierInactivite() {
    if (state.pinDefini &&
        !state.verrouille &&
        horloge().difference(_derniereActivite) >= state.delai) {
      state = state.copie(verrouille: true);
    }
  }

  void verrouiller() {
    if (state.pinDefini) state = state.copie(verrouille: true);
  }

  /// Renvoie vrai si le PIN est bon. Au 5e échec, la session est fermée.
  Future<bool> deverrouiller(String pin) async {
    final membreId = _membreId;
    if (membreId == null) return false;
    final empreinte = await ref.read(stockageSessionProvider).lirePin(membreId);
    if (empreinte != null && EmpreintePin.verifier(pin, empreinte)) {
      _derniereActivite = horloge();
      state = state.copie(verrouille: false, echecs: 0);
      return true;
    }
    final echecs = state.echecs + 1;
    state = state.copie(echecs: echecs);
    if (echecs >= essaisMax) {
      await ref.read(sessionProvider.notifier).deconnexion();
    }
    return false;
  }

  /// Définit le PIN sur le téléphone et, si le réseau le permet, sur le serveur.
  /// Renvoie faux si le serveur n'a pas pu être prévenu (il le sera au prochain choix de PIN).
  Future<bool> definirPin(String pin) async {
    final membreId = _membreId;
    final erreur = EmpreintePin.valider(pin);
    if (membreId == null || erreur != null) throw ArgumentError(erreur);
    await ref
        .read(stockageSessionProvider)
        .ecrirePin(membreId, EmpreintePin.calculer(pin));
    _derniereActivite = horloge();
    state = state.copie(pinDefini: true, verrouille: false, echecs: 0);
    try {
      await ref.read(apiProvider).definirPin(pin);
      return true;
    } on ErreurApi catch (e) {
      if (e.estReseau) return false;
      rethrow;
    }
  }

  Future<void> supprimerPin() async {
    final membreId = _membreId;
    if (membreId == null) return;
    await ref.read(stockageSessionProvider).ecrirePin(membreId, null);
    state = state.copie(pinDefini: false, verrouille: false, echecs: 0);
  }

  Future<void> changerDelai(int minutes) async {
    await ref.read(baseLocaleProvider).ecrireMeta('delai_verrou', '$minutes');
    state = state.copie(delai: Duration(minutes: minutes));
  }
}
