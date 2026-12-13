import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/operations/service_operations.dart';
import '../domain/rapports.dart';
import 'donnees.dart';
import 'fournisseurs.dart';
import 'session.dart';

/// SP-70 — Tableau de bord du jour, lu sur le serveur.
final tableauDeBordProvider = FutureProvider.autoDispose<TableauDeBord>(
  (ref) => ref.read(apiProvider).tableauDeBord(),
);

/// SP-53 — Calcul de caisse d'un jour (AAAA-MM-JJ). La file est envoyée d'abord, pour que le
/// calcul compte les ventes encore sur le téléphone.
final caisseProvider = FutureProvider.autoDispose.family<RapportCaisse, String>(
  (ref, jour) async {
    try {
      await ref.read(synchroProvider.notifier).lancer();
    } catch (_) {
      // Hors ligne : la lecture ci-dessous échouera avec un message clair.
    }
    return ref.read(apiProvider).caisse(jour);
  },
);

/// Sprint 6 — Prévision « À commander », lue sur le serveur, par durée de couverture.
final reapprovisionnementProvider = FutureProvider.autoDispose
    .family<Reapprovisionnement, int>(
      (ref, couverture) =>
          ref.read(apiProvider).reapprovisionnement(couverture: couverture),
    );

String jourDuTelephone([DateTime? maintenant]) =>
    jourIso(maintenant ?? DateTime.now());

const _clePremiersPasMasques = 'premiers_pas_masques';

/// SP-101 — Avancement des premiers pas du gérant.
final premiersPasProvider = StreamProvider.autoDispose<PremiersPas>(
  (ref) => ref.watch(baseLocaleProvider).premiersPas(),
);

final premiersPasMasquesProvider =
    AsyncNotifierProvider<PremiersPasMasquesNotifier, bool>(
      PremiersPasMasquesNotifier.new,
    );

class PremiersPasMasquesNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    ref.watch(sessionProvider);
    return await ref
            .read(baseLocaleProvider)
            .lireMeta(_clePremiersPasMasques) ==
        '1';
  }

  Future<void> masquer() async {
    await ref.read(baseLocaleProvider).ecrireMeta(_clePremiersPasMasques, '1');
    state = const AsyncData(true);
  }
}
