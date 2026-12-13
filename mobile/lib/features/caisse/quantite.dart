import 'package:material_ui/material_ui.dart';

import '../../core/quantites.dart';
import '../../data/local/base_locale.dart';
import '../catalogue/dialogues.dart';

/// Saisie d'une quantité (vente au poids ou au litre) ; renvoie des millièmes ou null.
Future<int?> demanderQuantite(
  BuildContext context,
  String nom,
  Unite unite, {
  int? initiale,
}) async {
  final texte = await demanderTexte(
    context,
    titre: nom,
    libelle: 'Quantité (${unite.libelle.toLowerCase()})',
    initial: initiale == null ? '' : formaterQuantite(initiale),
    clavier: TextInputType.numberWithOptions(decimal: unite.decimale),
    valider: (v) {
      final q = lireQuantite(v);
      if (q == null || q <= 0) return 'Quantité invalide.';
      if (!unite.decimale && q % millieme != 0) return 'Nombre entier attendu.';
      return null;
    },
  );
  return texte == null ? null : lireQuantite(texte);
}
