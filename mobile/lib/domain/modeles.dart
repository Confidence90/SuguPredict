/// Modèles échangés avec l'API (voir docs/conception/05-api.md).
library;

enum Role {
  gerant('Gérant'),
  caissier('Caissier'),
  magasinier('Magasinier'),
  comptable('Comptable');

  const Role(this.libelle);
  final String libelle;

  static Role depuis(String valeur) => Role.values.byName(valeur);
}

class Jetons {
  const Jetons({required this.acces, required this.rafraichissement});

  factory Jetons.fromJson(Map<String, dynamic> json) => Jetons(
    acces: json['acces'] as String,
    rafraichissement: json['rafraichissement'] as String,
  );

  final String acces;
  final String rafraichissement;

  Map<String, dynamic> toJson() => {
    'acces': acces,
    'rafraichissement': rafraichissement,
  };
}

class Utilisateur {
  const Utilisateur({
    required this.id,
    required this.telephone,
    required this.nomComplet,
    required this.estVerifie,
    required this.doitChangerMotDePasse,
  });

  factory Utilisateur.fromJson(Map<String, dynamic> json) => Utilisateur(
    id: json['id'] as String,
    telephone: json['telephone'] as String,
    nomComplet: json['nom_complet'] as String,
    estVerifie: json['est_verifie'] as bool,
    doitChangerMotDePasse: json['doit_changer_mot_de_passe'] as bool,
  );

  final String id;
  final String telephone;
  final String nomComplet;
  final bool estVerifie;
  final bool doitChangerMotDePasse;

  Utilisateur avecMotDePasseChange() => Utilisateur(
    id: id,
    telephone: telephone,
    nomComplet: nomComplet,
    estVerifie: estVerifie,
    doitChangerMotDePasse: false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'telephone': telephone,
    'nom_complet': nomComplet,
    'est_verifie': estVerifie,
    'doit_changer_mot_de_passe': doitChangerMotDePasse,
  };
}

/// Boutique dont la personne est membre, telle que renvoyée à la connexion.
class Adhesion {
  const Adhesion({
    required this.boutiqueId,
    required this.boutiqueNom,
    required this.membreId,
    required this.role,
  });

  factory Adhesion.fromJson(Map<String, dynamic> json) => Adhesion(
    boutiqueId: json['boutique_id'] as String,
    boutiqueNom: json['boutique_nom'] as String,
    membreId: json['membre_id'] as String,
    role: Role.depuis(json['role'] as String),
  );

  final String boutiqueId;
  final String boutiqueNom;
  final String membreId;
  final Role role;
}

class Boutique {
  const Boutique({
    required this.id,
    required this.nom,
    required this.adresse,
    required this.telephone,
    required this.plafondRemisePct,
    required this.statut,
    this.finEssai,
  });

  factory Boutique.fromJson(Map<String, dynamic> json) => Boutique(
    id: json['id'] as String,
    nom: json['nom'] as String,
    adresse: (json['adresse'] as String?) ?? '',
    telephone: (json['telephone'] as String?) ?? '',
    plafondRemisePct: (json['plafond_remise_pct'] as int?) ?? 0,
    statut: json['statut'] as String,
    finEssai: json['fin_essai'] == null
        ? null
        : DateTime.parse(json['fin_essai'] as String),
  );

  final String id;
  final String nom;
  final String adresse;
  final String telephone;
  final int plafondRemisePct;
  final String statut;
  final DateTime? finEssai;

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'adresse': adresse,
    'telephone': telephone,
    'plafond_remise_pct': plafondRemisePct,
    'statut': statut,
    'fin_essai': finEssai?.toIso8601String().substring(0, 10),
  };
}

/// Le membre courant (rôle et préfixe de reçu).
class Membre {
  const Membre({
    required this.id,
    required this.role,
    required this.prefixeRecu,
  });

  factory Membre.fromJson(Map<String, dynamic> json) => Membre(
    id: json['id'] as String,
    role: Role.depuis(json['role'] as String),
    prefixeRecu: json['prefixe_recu'] as String,
  );

  final String id;
  final Role role;
  final String prefixeRecu;

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.name,
    'prefixe_recu': prefixeRecu,
  };
}

/// Réponse de GET /moi : profil, boutique, rôle et permissions.
class Profil {
  const Profil({
    required this.utilisateur,
    required this.boutique,
    required this.membre,
    required this.permissions,
    this.pinDefini = false,
    this.dernierNumeroRecu,
  });

  factory Profil.fromJson(Map<String, dynamic> json) => Profil(
    utilisateur: Utilisateur.fromJson(
      json['utilisateur'] as Map<String, dynamic>,
    ),
    boutique: json['boutique'] == null
        ? null
        : Boutique.fromJson(json['boutique'] as Map<String, dynamic>),
    membre: json['membre'] == null
        ? null
        : Membre.fromJson(json['membre'] as Map<String, dynamic>),
    permissions: (json['permissions'] as List).cast<String>().toSet(),
    pinDefini: (json['pin_defini'] as bool?) ?? false,
    dernierNumeroRecu: json['dernier_numero_recu'] as String?,
  );

  final Utilisateur utilisateur;
  final Boutique? boutique;
  final Membre? membre;
  final Set<String> permissions;
  final bool pinDefini;

  /// Dernier reçu connu du serveur pour ce membre : un nouveau téléphone repart du suivant.
  final String? dernierNumeroRecu;

  Map<String, dynamic> toJson() => {
    'utilisateur': utilisateur.toJson(),
    'boutique': boutique?.toJson(),
    'membre': membre?.toJson(),
    'permissions': permissions.toList()..sort(),
    'pin_defini': pinDefini,
    'dernier_numero_recu': dernierNumeroRecu,
  };
}

/// Un employé, vu par le gérant (écran Employés).
class Employe {
  const Employe({
    required this.id,
    required this.telephone,
    required this.nomComplet,
    required this.role,
    required this.actif,
    required this.prefixeRecu,
  });

  factory Employe.fromJson(Map<String, dynamic> json) => Employe(
    id: json['id'] as String,
    telephone: json['telephone'] as String,
    nomComplet: json['nom_complet'] as String,
    role: Role.depuis(json['role'] as String),
    actif: json['actif'] as bool,
    prefixeRecu: json['prefixe_recu'] as String,
  );

  final String id;
  final String telephone;
  final String nomComplet;
  final Role role;
  final bool actif;
  final String prefixeRecu;
}
