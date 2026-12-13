import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/quantites.dart';
import '../data/local/base_locale.dart';
import '../domain/panier.dart';

final panierProvider = NotifierProvider<PanierNotifier, Panier>(
  PanierNotifier.new,
);

/// Panier de la caisse (SP-30) : ajout, quantité, retrait, total.
class PanierNotifier extends Notifier<Panier> {
  @override
  Panier build() => const Panier();

  /// Ajoute `quantite` (1 par défaut) ; un produit déjà présent voit sa quantité augmenter.
  void ajouter(
    Produit produit, {
    required bool decimale,
    int quantite = millieme,
  }) {
    final lignes = [...state.lignes];
    final i = lignes.indexWhere((l) => l.produitId == produit.id);
    if (i >= 0) {
      lignes[i] = lignes[i].avecQuantite(lignes[i].quantite + quantite);
    } else {
      lignes.add(
        LignePanier(
          produitId: produit.id,
          nom: produit.nom,
          prixUnitaire: produit.prixVente,
          quantite: quantite,
          decimale: decimale,
        ),
      );
    }
    state = Panier(lignes);
  }

  /// Fixe la quantité d'une ligne ; zéro ou moins la retire.
  void changerQuantite(String produitId, int quantite) {
    state = Panier([
      for (final l in state.lignes)
        if (l.produitId != produitId)
          l
        else if (quantite > 0)
          l.avecQuantite(quantite),
    ]);
  }

  void retirer(String produitId) => changerQuantite(produitId, 0);

  void vider() => state = const Panier();
}
