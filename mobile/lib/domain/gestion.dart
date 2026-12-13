import '../core/quantites.dart';

int _q(Object? v) => lireQuantite('$v') ?? 0;

/// Mouvement de stock d'un produit (SP-43).
class Mouvement {
  const Mouvement({
    required this.type,
    required this.quantite,
    required this.date,
    this.motif = '',
    this.note = '',
    this.auteur,
  });

  factory Mouvement.fromJson(Map<String, dynamic> j) => Mouvement(
    type: j['type'] as String,
    quantite: _q(j['quantite']),
    date: DateTime.parse(j['occurred_at'] as String),
    motif: (j['motif'] as String?) ?? '',
    note: (j['note'] as String?) ?? '',
    auteur: j['auteur'] as String?,
  );

  final String type;
  final int quantite;
  final DateTime date;
  final String motif;
  final String note;
  final String? auteur;

  String get libelle => switch (type) {
    'vente' => 'Vente',
    'annulation_vente' => 'Annulation de vente',
    'reception' => 'Réception',
    'ajustement' => 'Ajustement',
    'inventaire' => 'Inventaire',
    'stock_initial' => 'Stock initial',
    _ => type,
  };
}

class LigneEcart {
  const LigneEcart({
    required this.produitNom,
    required this.compte,
    required this.theorique,
    required this.ecart,
    required this.valeur,
  });

  factory LigneEcart.fromJson(Map<String, dynamic> j) => LigneEcart(
    produitNom: j['produit_nom'] as String,
    compte: _q(j['quantite_comptee']),
    theorique: _q(j['quantite_theorique']),
    ecart: _q(j['ecart']),
    valeur: j['valeur_ecart'] as int,
  );

  final String produitNom;
  final int compte;
  final int theorique;
  final int ecart;
  final int valeur;
}

/// Inventaire lu sur le serveur (SP-42).
class InventaireServeur {
  const InventaireServeur({
    required this.id,
    required this.statut,
    required this.commenceLe,
    required this.creePar,
    required this.nombreLignes,
    this.lignes = const [],
    this.valeurEcarts = 0,
  });

  factory InventaireServeur.fromJson(Map<String, dynamic> j) =>
      InventaireServeur(
        id: j['id'] as String,
        statut: j['statut'] as String,
        commenceLe: DateTime.parse(j['commence_le'] as String),
        creePar: j['cree_par_nom'] as String,
        nombreLignes: j['nombre_lignes'] as int,
        lignes: [
          for (final l in (j['lignes'] as List? ?? const []))
            LigneEcart.fromJson(l as Map<String, dynamic>),
        ],
        valeurEcarts: (j['valeur_ecarts'] as int?) ?? 0,
      );

  final String id;
  final String statut;
  final DateTime commenceLe;
  final String creePar;
  final int nombreLignes;
  final List<LigneEcart> lignes;
  final int valeurEcarts;

  bool get enCours => statut == 'en_cours';
}

const categoriesDepense = {
  'loyer': 'Loyer',
  'electricite': 'Électricité, eau',
  'transport': 'Transport',
  'salaires': 'Salaires',
  'achats_divers': 'Petits achats',
  'taxes': 'Taxes, patente',
  'telephone': 'Téléphone, internet',
  'autre': 'Autre',
};

/// Dépense (SP-50), lue sur le serveur ou encore en attente sur le téléphone.
class Depense {
  const Depense({
    required this.id,
    required this.categorie,
    required this.montant,
    required this.date,
    this.note = '',
    this.auteur,
    this.enAttente = false,
  });

  factory Depense.fromJson(Map<String, dynamic> j, {bool enAttente = false}) =>
      Depense(
        id: j['id'] as String,
        categorie: (j['categorie'] as String?) ?? 'autre',
        montant: (j['montant'] as int?) ?? 0,
        date: DateTime.parse((j['date'] as String?) ?? '1970-01-01'),
        note: (j['note'] as String?) ?? '',
        auteur: j['auteur'] as String?,
        enAttente: enAttente,
      );

  final String id;
  final String categorie;
  final int montant;
  final DateTime date;
  final String note;
  final String? auteur;
  final bool enAttente;

  String get libelle => categoriesDepense[categorie] ?? categorie;
}

/// Opération refusée par le serveur (SP-64).
class Rejet {
  const Rejet({
    required this.type,
    required this.motif,
    required this.date,
    this.auteur,
    this.detail,
  });

  factory Rejet.fromJson(Map<String, dynamic> j) => Rejet(
    type: j['type'] as String,
    motif: j['motif'] as String,
    date: DateTime.parse(j['occurred_at'] as String),
    auteur: j['auteur'] as String?,
    detail: j['detail']?.toString(),
  );

  final String type;
  final String motif;
  final DateTime date;
  final String? auteur;
  final String? detail;

  String get libelleType => switch (type) {
    'vente.enregistrer' => 'Vente',
    'vente.annuler' => 'Annulation de vente',
    'reception.enregistrer' => 'Réception',
    'stock.ajuster' => 'Ajustement de stock',
    'inventaire.compter' => "Comptage d'inventaire",
    'inventaire.valider' => "Validation d'inventaire",
    'remboursement.enregistrer' => 'Remboursement',
    'depense.enregistrer' => 'Dépense',
    'client.enregistrer' => 'Client',
    'fournisseur.enregistrer' => 'Fournisseur',
    _ => type,
  };

  String get libelleMotif => switch (motif) {
    'permission_refusee' => 'Droit insuffisant',
    'donnees_invalides' => 'Données refusées',
    'inventaire_valide' => 'Inventaire déjà validé',
    'membre_inactif' => 'Employé désactivé',
    _ => motif,
  };
}
