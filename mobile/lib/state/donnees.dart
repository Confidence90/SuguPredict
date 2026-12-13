import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/base_locale.dart';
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

class EtatSynchro {
  const EtatSynchro({
    this.enCours = false,
    this.derniere,
    this.horsLigne = false,
    this.rejetees = 0,
  });

  final bool enCours;
  final DateTime? derniere;

  /// La dernière tentative a échoué faute de réseau.
  final bool horsLigne;

  /// Opérations refusées par le serveur lors de la dernière synchronisation.
  final int rejetees;
}

final synchroProvider = NotifierProvider<SynchroNotifier, EtatSynchro>(
  SynchroNotifier.new,
);

/// Lance la synchronisation à l'ouverture de la boutique et à la demande (tirer pour rafraîchir).
/// Les réessais automatiques avec délai croissant arrivent au sprint 3 (SP-61).
class SynchroNotifier extends Notifier<EtatSynchro> {
  @override
  EtatSynchro build() {
    ref.listen(sessionProvider, (avant, apres) {
      if (apres is MembreConnecte && avant is! MembreConnecte) lancer();
    }, fireImmediately: true);
    return const EtatSynchro();
  }

  Future<void> lancer() async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte || state.enCours) return;
    state = EtatSynchro(enCours: true, derniere: state.derniere);
    try {
      final bilan = await ref
          .read(serviceSynchroProvider)
          .synchroniser(session.profil);
      state = EtatSynchro(derniere: DateTime.now(), rejetees: bilan.rejetees);
    } catch (e) {
      state = EtatSynchro(
        derniere: state.derniere,
        horsLigne: estErreurReseau(e),
      );
      if (!estErreurReseau(e)) rethrow;
    }
  }
}

final nombreEnAttenteProvider = StreamProvider<int>(
  (ref) => ref.watch(baseLocaleProvider).nombreEnAttente(),
);
