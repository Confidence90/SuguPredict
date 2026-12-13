import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/base_locale.dart';
import '../domain/gestion.dart';
import '../domain/stock.dart';
import 'catalogue.dart';
import 'donnees.dart';
import 'fournisseurs.dart';

final produitsActifsProvider = StreamProvider.autoDispose<List<Produit>>(
  (ref) => ref.watch(baseLocaleProvider).produitsActifs(),
);

/// SP-44, SP-45 — État du stock calculé sur le téléphone.
final etatStockProvider = Provider.autoDispose<AsyncValue<EtatStock>>((ref) {
  final produits = ref.watch(produitsActifsProvider);
  final categories = ref.watch(categoriesProvider).value ?? const [];
  return produits.whenData(
    (p) => EtatStock(p, {for (final c in categories) c.id: c.nom}),
  );
});

final produitSurveilleProvider = StreamProvider.autoDispose
    .family<Produit?, String>(
      (ref, id) => ref.watch(baseLocaleProvider).surveillerProduit(id),
    );

final mouvementsProvider = FutureProvider.autoDispose
    .family<List<Mouvement>, String>(
      (ref, produitId) => ref.read(apiProvider).mouvements(produitId),
    );

final debiteursProvider = StreamProvider.autoDispose.family<List<Client>, bool>(
  (ref, parAnciennete) =>
      ref.watch(baseLocaleProvider).debiteurs(parAnciennete: parAnciennete),
);

final clientSurveilleProvider = StreamProvider.autoDispose
    .family<Client?, String>(
      (ref, id) => ref.watch(baseLocaleProvider).surveillerClient(id),
    );

/// Dépenses d'un mois « AAAA-MM » lues sur le serveur.
final depensesServeurProvider = FutureProvider.autoDispose
    .family<List<Depense>, String>((ref, mois) async {
      final debut = DateTime.parse('$mois-01');
      final fin = DateTime(debut.year, debut.month + 1, 0);
      String jour(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return ref.read(apiProvider).depenses(du: jour(debut), au: jour(fin));
    });

/// Dépenses saisies sur ce téléphone, pas encore envoyées.
final depensesEnAttenteProvider = StreamProvider.autoDispose<List<Depense>>(
  (ref) => ref
      .watch(baseLocaleProvider)
      .depensesEnAttente()
      .map(
        (ops) => [
          for (final o in ops)
            Depense.fromJson(
              jsonDecode(o.payload) as Map<String, dynamic>,
              enAttente: true,
            ),
        ],
      ),
);

final rejetsServeurProvider = FutureProvider.autoDispose<List<Rejet>>(
  (ref) => ref.read(apiProvider).rejets(),
);

final rejetsLocauxProvider = StreamProvider.autoDispose<List<Operation>>(
  (ref) => ref.watch(baseLocaleProvider).operationsRejetees(),
);

final inventairesServeurProvider =
    FutureProvider.autoDispose<List<InventaireServeur>>(
      (ref) => ref.read(apiProvider).inventaires(),
    );

final inventaireServeurProvider = FutureProvider.autoDispose
    .family<InventaireServeur, String>(
      (ref, id) => ref.read(apiProvider).inventaire(id),
    );

const _cleBrouillon = 'inventaire_brouillon';

final brouillonInventaireProvider =
    AsyncNotifierProvider<BrouillonNotifier, BrouillonInventaire?>(
      BrouillonNotifier.new,
    );

/// Comptage en cours, gardé sur le téléphone pour reprendre plus tard (SP-42).
class BrouillonNotifier extends AsyncNotifier<BrouillonInventaire?> {
  @override
  Future<BrouillonInventaire?> build() async {
    final texte = await ref.read(baseLocaleProvider).lireMeta(_cleBrouillon);
    return texte == null || texte.isEmpty
        ? null
        : BrouillonInventaire.depuisJson(texte);
  }

  Future<void> _ecrire(BrouillonInventaire? b) async {
    await ref
        .read(baseLocaleProvider)
        .ecrireMeta(_cleBrouillon, b?.enJson() ?? '');
    state = AsyncData(b);
  }

  Future<void> commencer(List<String> categories) => _ecrire(
    BrouillonInventaire(
      id: ref.read(serviceOperationsProvider).nouvelIdentifiant(),
      categories: categories,
    ),
  );

  Future<void> compter(String produitId, int? quantite) async {
    final b = state.value;
    if (b != null) await _ecrire(b.avecCompte(produitId, quantite));
  }

  Future<void> abandonner() => _ecrire(null);
}

/// Validation en ligne d'un inventaire compté ailleurs (POST /inventaires/{id}/validation).
final apiValidationInventaireProvider = Provider<Future<void> Function(String)>(
  (ref) =>
      (id) => ref.read(apiProvider).validerInventaire(id),
);
