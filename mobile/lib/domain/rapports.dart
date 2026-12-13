import '../core/quantites.dart';

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

/// Mention obligatoire sur chaque chiffre financier (SP-54).
const avertissementEstimation =
    'Estimation de gestion, pas une comptabilité certifiée.';

/// Chiffres d'une journée (ou d'une période) calculés par le serveur.
class ResumePeriode {
  const ResumePeriode({
    this.ventesNombre = 0,
    this.ventesTotal = 0,
    this.remises = 0,
    this.panierMoyen = 0,
    this.margeBrute = 0,
    this.depenses = 0,
    this.beneficeEstime = 0,
  });

  factory ResumePeriode.fromJson(Map<String, dynamic> j) => ResumePeriode(
    ventesNombre: _i(j['ventes_nombre']),
    ventesTotal: _i(j['ventes_total']),
    remises: _i(j['remises']),
    panierMoyen: _i(j['panier_moyen']),
    margeBrute: _i(j['marge_brute']),
    depenses: _i(j['depenses']),
    beneficeEstime: _i(j['benefice_estime']),
  );

  final int ventesNombre;
  final int ventesTotal;
  final int remises;
  final int panierMoyen;
  final int margeBrute;
  final int depenses;
  final int beneficeEstime;
}

/// Variation en % d'aujourd'hui par rapport à hier ; null si hier vaut zéro.
int? variationPourcent(int aujourdhui, int hier) =>
    hier == 0 ? null : ((aujourdhui - hier) * 100 / hier).round();

class PointJour {
  const PointJour(this.jour, this.nombre, this.total);

  factory PointJour.fromJson(Map<String, dynamic> j) => PointJour(
    DateTime.parse(j['periode'] as String),
    _i(j['nombre']),
    _i(j['total']),
  );

  final DateTime jour;
  final int nombre;
  final int total;
}

class ProduitVendu {
  const ProduitVendu(this.nom, this.quantite, this.montant, this.unite);

  factory ProduitVendu.fromJson(Map<String, dynamic> j) => ProduitVendu(
    j['nom'] as String,
    lireQuantite('${j['quantite']}') ?? 0,
    _i(j['montant']),
    (j['unite'] as String?) ?? '',
  );

  final String nom;

  /// En millièmes.
  final int quantite;
  final int montant;
  final String unite;
}

class AlerteStock {
  const AlerteStock(this.nom, this.quantite, this.seuil, this.unite);

  factory AlerteStock.fromJson(Map<String, dynamic> j) => AlerteStock(
    j['nom'] as String,
    lireQuantite('${j['quantite']}') ?? 0,
    lireQuantite('${j['seuil_minimum']}') ?? 0,
    (j['unite'] as String?) ?? '',
  );

  final String nom;
  final int quantite;
  final int seuil;
  final String unite;
}

/// SP-70 — Tableau de bord du gérant.
class TableauDeBord {
  const TableauDeBord({
    required this.jour,
    required this.aujourdhui,
    required this.hier,
    required this.septJours,
    required this.topProduits,
    required this.sousSeuil,
    required this.alertes,
    required this.valeurStock,
    required this.dettesTotal,
    required this.debiteurs,
    required this.caisseCloturee,
    required this.ecartCaisse,
    required this.avertissement,
  });

  factory TableauDeBord.fromJson(Map<String, dynamic> j) {
    final stock = j['stock'] as Map<String, dynamic>;
    final dettes = j['dettes'] as Map<String, dynamic>;
    final caisse = j['caisse'] as Map<String, dynamic>;
    return TableauDeBord(
      jour: DateTime.parse(j['jour'] as String),
      aujourdhui: ResumePeriode.fromJson(
        j['aujourd_hui'] as Map<String, dynamic>,
      ),
      hier: ResumePeriode.fromJson(j['hier'] as Map<String, dynamic>),
      septJours: [
        for (final p in j['sept_jours'] as List)
          PointJour.fromJson(p as Map<String, dynamic>),
      ],
      topProduits: [
        for (final p in j['top_produits'] as List)
          ProduitVendu.fromJson(p as Map<String, dynamic>),
      ],
      sousSeuil: _i(stock['sous_seuil']),
      alertes: [
        for (final a in stock['alertes'] as List)
          AlerteStock.fromJson(a as Map<String, dynamic>),
      ],
      valeurStock: _i(stock['valeur_totale']),
      dettesTotal: _i(dettes['total']),
      debiteurs: _i(dettes['debiteurs']),
      caisseCloturee: caisse['cloturee'] as bool? ?? false,
      ecartCaisse: (caisse['ecart'] as num?)?.toInt(),
      avertissement: (j['avertissement'] as String?) ?? avertissementEstimation,
    );
  }

  final DateTime jour;
  final ResumePeriode aujourdhui;
  final ResumePeriode hier;
  final List<PointJour> septJours;
  final List<ProduitVendu> topProduits;
  final int sousSeuil;
  final List<AlerteStock> alertes;
  final int valeurStock;
  final int dettesTotal;
  final int debiteurs;
  final bool caisseCloturee;
  final int? ecartCaisse;
  final String avertissement;
}

class ClotureEnregistree {
  const ClotureEnregistree({
    required this.montantCompte,
    required this.soldeTheorique,
    required this.ecart,
    required this.cloturePar,
    required this.date,
    required this.version,
    this.note = '',
  });

  factory ClotureEnregistree.fromJson(Map<String, dynamic> j) =>
      ClotureEnregistree(
        montantCompte: _i(j['montant_compte']),
        soldeTheorique: _i(j['solde_theorique']),
        ecart: _i(j['ecart']),
        cloturePar: (j['cloturee_par'] as String?) ?? '',
        date: DateTime.parse(j['occurred_at'] as String),
        version: _i(j['version']),
        note: (j['note'] as String?) ?? '',
      );

  final int montantCompte;
  final int soldeTheorique;
  final int ecart;
  final String cloturePar;
  final DateTime date;
  final int version;
  final String note;
}

/// SP-53 — Calcul de caisse d'un jour.
class RapportCaisse {
  const RapportCaisse({
    required this.jour,
    this.ventesNombre = 0,
    this.ventesAnnulees = 0,
    this.ventesComptant = 0,
    this.ventesMobileMoney = 0,
    this.ventesAutre = 0,
    this.ventesCredit = 0,
    this.remboursementsRecus = 0,
    this.depenses = 0,
    this.soldeTheorique = 0,
    this.cloture,
    this.modifieDepuisCloture = false,
    this.avertissement = avertissementEstimation,
  });

  factory RapportCaisse.fromJson(Map<String, dynamic> j) => RapportCaisse(
    jour: DateTime.parse(j['jour'] as String),
    ventesNombre: _i(j['ventes_nombre']),
    ventesAnnulees: _i(j['ventes_annulees']),
    ventesComptant: _i(j['ventes_comptant']),
    ventesMobileMoney: _i(j['ventes_mobile_money']),
    ventesAutre: _i(j['ventes_autre']),
    ventesCredit: _i(j['ventes_credit']),
    remboursementsRecus: _i(j['remboursements_recus']),
    depenses: _i(j['depenses']),
    soldeTheorique: _i(j['solde_theorique']),
    cloture: j['cloture'] == null
        ? null
        : ClotureEnregistree.fromJson(j['cloture'] as Map<String, dynamic>),
    modifieDepuisCloture: j['modifie_depuis_cloture'] as bool? ?? false,
    avertissement: (j['avertissement'] as String?) ?? avertissementEstimation,
  );

  final DateTime jour;
  final int ventesNombre;
  final int ventesAnnulees;
  final int ventesComptant;
  final int ventesMobileMoney;
  final int ventesAutre;
  final int ventesCredit;
  final int remboursementsRecus;
  final int depenses;
  final int soldeTheorique;
  final ClotureEnregistree? cloture;
  final bool modifieDepuisCloture;
  final String avertissement;

  /// Écart entre l'argent compté et le solde théorique : positif = excédent.
  int ecart(int montantCompte) => montantCompte - soldeTheorique;
}

/// SP-101 — Les quatre premiers pas du gérant.
class PremiersPas {
  const PremiersPas({
    required this.membresActifs,
    required this.produits,
    required this.ventes,
  });

  final int membresActifs;
  final int produits;
  final int ventes;

  static const produitsAttendus = 5;

  bool get employeAjoute => membresActifs >= 2;
  bool get produitsAjoutes => produits >= produitsAttendus;
  bool get venteFaite => ventes > 0;

  /// La boutique existe toujours : c'est le premier pas, déjà franchi.
  int get faits =>
      1 + [employeAjoute, produitsAjoutes, venteFaite].where((e) => e).length;
  bool get termine => faits == 4;
}

/// Lien WhatsApp du support (SP-102) avec l'identifiant de la boutique ; null sans numéro.
Uri? lienSupport(
  String numero, {
  required String boutiqueId,
  required String boutiqueNom,
}) {
  final chiffres = numero.replaceAll(RegExp(r'[^0-9]'), '');
  if (chiffres.isEmpty) return null;
  final texte =
      "Bonjour, j'ai besoin d'aide sur SuguPredict.\n"
      'Boutique : $boutiqueNom\nIdentifiant : $boutiqueId';
  return Uri.https('wa.me', '/$chiffres', {'text': texte});
}

/// Sprint 6 — Une ligne de la prévision de réapprovisionnement (estimation simple).
class ProduitACommander {
  const ProduitACommander({
    required this.produitId,
    required this.nom,
    required this.unite,
    required this.quantite,
    required this.demandeJour,
    required this.joursRestants,
    required this.fournisseur,
    required this.delaiJours,
    required this.aCommander,
    required this.coutEstime,
    required this.statut,
    required this.confianceFaible,
  });

  factory ProduitACommander.fromJson(Map<String, dynamic> j) =>
      ProduitACommander(
        produitId: j['produit'] as String,
        nom: j['nom'] as String,
        unite: (j['unite'] as String?) ?? '',
        quantite: lireQuantite('${j['quantite']}') ?? 0,
        demandeJour: lireQuantite('${j['demande_jour']}') ?? 0,
        joursRestants: (j['jours_restants'] as num?)?.toInt(),
        fournisseur: j['fournisseur'] as String?,
        delaiJours: (j['delai_jours'] as num).toInt(),
        aCommander: lireQuantite('${j['a_commander']}') ?? 0,
        coutEstime: (j['cout_estime'] as num).toInt(),
        statut: j['statut'] as String,
        confianceFaible: j['confiance'] == 'faible',
      );

  final String produitId;
  final String nom;
  final String unite;

  /// Quantités en millièmes.
  final int quantite;
  final int demandeJour;
  final int? joursRestants;
  final String? fournisseur;
  final int delaiJours;
  final int aCommander;
  final int coutEstime;

  /// rupture, urgent, a_prevoir ou suffisant.
  final String statut;
  final bool confianceFaible;
}

class Reapprovisionnement {
  const Reapprovisionnement({
    required this.couvertureJours,
    required this.produits,
    required this.nombreACommander,
    required this.ruptures,
    required this.coutEstime,
    required this.methode,
    required this.avertissement,
  });

  factory Reapprovisionnement.fromJson(Map<String, dynamic> j) {
    final resume = j['resume'] as Map<String, dynamic>;
    return Reapprovisionnement(
      couvertureJours: (j['couverture_jours'] as num).toInt(),
      produits: [
        for (final p in j['produits'] as List)
          ProduitACommander.fromJson(p as Map<String, dynamic>),
      ],
      nombreACommander: (resume['a_commander'] as num).toInt(),
      ruptures: (resume['ruptures'] as num).toInt(),
      coutEstime: (resume['cout_estime'] as num).toInt(),
      methode: (j['methode'] as String?) ?? '',
      avertissement: (j['avertissement'] as String?) ?? '',
    );
  }

  final int couvertureJours;
  final List<ProduitACommander> produits;
  final int nombreACommander;
  final int ruptures;
  final int coutEstime;
  final String methode;
  final String avertissement;

  List<ProduitACommander> get aCommander =>
      produits.where((p) => p.statut != 'suffisant').toList();
}
