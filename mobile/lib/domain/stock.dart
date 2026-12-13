import 'dart:convert';

import '../core/quantites.dart';
import '../data/local/base_locale.dart';

/// Valeur d'une quantité au prix d'achat moyen ; un stock négatif vaut zéro (SP-45).
int valeurStock(int milliemes, int prixAchatMoyen) =>
    milliemes <= 0 ? 0 : totalLigne(milliemes, prixAchatMoyen);

/// Sous le seuil quand la quantité est inférieure ou égale au seuil (SP-44).
bool sousSeuil(Produit p) => p.seuilMinimum > 0 && p.stock <= p.seuilMinimum;

/// Quantité à commander pour revenir au seuil.
int aCommander(Produit p) => sousSeuil(p) ? p.seuilMinimum - p.stock : 0;

class ValeurCategorie {
  const ValeurCategorie(this.nom, this.valeur);

  final String nom;
  final int valeur;
}

/// État du stock calculé sur le téléphone, même hors ligne.
class EtatStock {
  EtatStock(List<Produit> produits, Map<String, String> nomsCategories)
    : produits = [
        ...produits.where(sousSeuil),
        ...produits.where((p) => !sousSeuil(p)),
      ] {
    final parCategorie = <String, int>{};
    for (final p in produits) {
      final nom = nomsCategories[p.categorieId] ?? 'Sans catégorie';
      parCategorie[nom] =
          (parCategorie[nom] ?? 0) + valeurStock(p.stock, p.prixAchatMoyen);
    }
    categories = [
      for (final e in parCategorie.entries) ValeurCategorie(e.key, e.value),
    ]..sort((a, b) => b.valeur.compareTo(a.valeur));
  }

  final List<Produit> produits;
  late final List<ValeurCategorie> categories;

  int get valeurTotale => categories.fold(0, (s, c) => s + c.valeur);
  int get nombreSousSeuil => produits.where(sousSeuil).length;
}

enum MotifAjustement {
  casse('casse', 'Casse'),
  peremption('peremption', 'Péremption'),
  vol('vol', 'Vol'),
  erreur('erreur', 'Erreur de saisie'),
  autre('autre', 'Autre');

  const MotifAjustement(this.code, this.libelle);

  final String code;
  final String libelle;
}

/// Comptage d'inventaire en cours sur ce téléphone, gardé pour la reprise (SP-42).
class BrouillonInventaire {
  const BrouillonInventaire({
    required this.id,
    required this.categories,
    this.comptes = const {},
    this.envoye = false,
  });

  factory BrouillonInventaire.depuisJson(String texte) {
    final j = jsonDecode(texte) as Map<String, dynamic>;
    return BrouillonInventaire(
      id: j['id'] as String,
      categories: (j['categories'] as List).cast<String>(),
      comptes: (j['comptes'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v as int),
      ),
      envoye: (j['envoye'] as bool?) ?? false,
    );
  }

  final String id;

  /// Catégories choisies ; « null » dans la liste désigne les produits sans catégorie.
  final List<String> categories;

  /// Quantité comptée par produit, en millièmes.
  final Map<String, int> comptes;
  final bool envoye;

  String enJson() => jsonEncode({
    'id': id,
    'categories': categories,
    'comptes': comptes,
    'envoye': envoye,
  });

  BrouillonInventaire avecCompte(String produitId, int? quantite) {
    final nouveaux = {...comptes}..remove(produitId);
    if (quantite != null) nouveaux[produitId] = quantite;
    return BrouillonInventaire(
      id: id,
      categories: categories,
      comptes: nouveaux,
    );
  }

  BrouillonInventaire marqueEnvoye() => BrouillonInventaire(
    id: id,
    categories: categories,
    comptes: comptes,
    envoye: true,
  );

  bool concerne(Produit p) => categories.contains(p.categorieId ?? 'null');
}

class EcartInventaire {
  const EcartInventaire(this.produit, this.compte);

  final Produit produit;
  final int compte;

  int get ecart => compte - produit.stock;
  int get valeur {
    final v = totalLigne(ecart.abs(), produit.prixAchatMoyen);
    return ecart < 0 ? -v : v;
  }
}

/// Écarts estimés sur le téléphone, avant envoi : comptage − stock local.
List<EcartInventaire> ecartsLocaux(
  BrouillonInventaire brouillon,
  List<Produit> produits,
) => [
  for (final p in produits)
    if (brouillon.comptes.containsKey(p.id))
      EcartInventaire(p, brouillon.comptes[p.id]!),
]..sort((a, b) => a.valeur.compareTo(b.valeur));
