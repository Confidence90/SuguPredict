import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/base_locale.dart';
import '../domain/etat_session.dart';
import '../domain/ventes.dart';
import 'donnees.dart';
import 'fournisseurs.dart';
import 'session.dart';

final rechercheClientsProvider = StreamProvider.autoDispose
    .family<List<Client>, String>(
      (ref, q) => ref.watch(baseLocaleProvider).rechercherClients(q),
    );

final fournisseursProvider = StreamProvider.autoDispose<List<Fournisseur>>(
  (ref) => ref.watch(baseLocaleProvider).fournisseursActifs(),
);

/// Ventes encore sur le téléphone, affichées en tête de l'historique.
final ventesEnAttenteProvider =
    StreamProvider.autoDispose<List<VenteHistorique>>((ref) async* {
      final base = ref.watch(baseLocaleProvider);
      await for (final ops in base.ventesEnAttente()) {
        final noms = await base.nomsProduits();
        yield [
          for (final o in ops)
            VenteHistorique.depuisOperation(
              o.payload,
              o.occurredAt,
              nomsProduits: noms,
            ),
        ];
      }
    });

final annulationsEnAttenteProvider = StreamProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(baseLocaleProvider).annulationsEnAttente(),
);

/// Ventes du jour donné (AAAA-MM-JJ) lues sur le serveur. Sans réseau : erreur réseau, et
/// l'écran n'affiche que les ventes du téléphone.
final ventesServeurProvider = FutureProvider.autoDispose
    .family<List<VenteHistorique>, String>((ref, jour) async {
      final session = ref.watch(sessionProvider);
      if (session is! MembreConnecte) return const [];
      return ref.read(apiProvider).ventes(du: jour, au: jour);
    });
