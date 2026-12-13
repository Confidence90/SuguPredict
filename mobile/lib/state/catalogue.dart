import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/base_locale.dart';
import 'donnees.dart';

final rechercheProduitsProvider = StreamProvider.autoDispose
    .family<List<Produit>, String>(
      (ref, recherche) =>
          ref.watch(baseLocaleProvider).rechercherProduits(recherche),
    );

final categoriesProvider = StreamProvider.autoDispose<List<Categorie>>(
  (ref) => ref.watch(baseLocaleProvider).categoriesActives(),
);

final unitesProvider = StreamProvider.autoDispose<List<Unite>>(
  (ref) => ref.watch(baseLocaleProvider).unitesActives(),
);

/// Unités indexées par identifiant, pour l'affichage des listes.
final unitesParIdProvider = Provider.autoDispose<Map<String, Unite>>((ref) {
  final unites = ref.watch(unitesProvider).value ?? const [];
  return {for (final u in unites) u.id: u};
});
