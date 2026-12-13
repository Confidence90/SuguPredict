import '../core/quantites.dart';

/// Une ligne du panier. La quantité est en millièmes (1 pièce = 1000).
class LignePanier {
  const LignePanier({
    required this.produitId,
    required this.nom,
    required this.prixUnitaire,
    required this.quantite,
    required this.decimale,
  });

  final String produitId;
  final String nom;
  final int prixUnitaire;
  final int quantite;

  /// L'unité accepte les fractions (kg, litre).
  final bool decimale;

  int get total => totalLigne(quantite, prixUnitaire);

  LignePanier avecQuantite(int q) => LignePanier(
    produitId: produitId,
    nom: nom,
    prixUnitaire: prixUnitaire,
    quantite: q,
    decimale: decimale,
  );
}

class Panier {
  const Panier([this.lignes = const []]);

  final List<LignePanier> lignes;

  int get total => lignes.fold(0, (s, l) => s + l.total);
  int get nombreArticles => lignes.length;
  bool get estVide => lignes.isEmpty;
}

enum ModeReglement {
  especes('especes', 'Espèces'),
  mobileMoney('mobile_money_declare', 'Mobile money (déclaré)'),
  autre('autre', 'Autre (déclaré)');

  const ModeReglement(this.code, this.libelle);

  /// Valeur attendue par l'API.
  final String code;

  /// Libellé affiché : « déclaré », car l'application ne vérifie aucun paiement (SP-32).
  final String libelle;
}

/// Remise maximale qu'un caissier accorde seul : `plafondPct` % du total (SP-31).
int plafondRemise(int totalBrut, int plafondPct) =>
    totalBrut * plafondPct ~/ 100;

/// Dette du client après la vente, et si elle dépasse son plafond (SP-33). Le dépassement est
/// signalé mais n'empêche pas la vente : le serveur le note au journal d'audit.
bool depassePlafondCredit({
  required int solde,
  required int credit,
  required int? plafond,
}) => plafond != null && credit > 0 && solde + credit > plafond;
