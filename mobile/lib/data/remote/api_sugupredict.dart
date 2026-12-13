import '../../domain/gestion.dart';
import '../../domain/modeles.dart';
import '../../domain/rapports.dart';
import '../../domain/ventes.dart';
import 'client_api.dart';

class ResultatInscription {
  const ResultatInscription({required this.statut, required this.message});

  /// `code_envoye` ou `en_attente_activation` (pilote : activation manuelle).
  final String statut;
  final String message;

  bool get enAttenteActivation => statut == 'en_attente_activation';
}

class ReponseConnexion {
  const ReponseConnexion({
    required this.jetons,
    required this.utilisateur,
    required this.boutiques,
  });

  factory ReponseConnexion.fromJson(Map<String, dynamic> json) =>
      ReponseConnexion(
        jetons: Jetons.fromJson(json['jetons'] as Map<String, dynamic>),
        utilisateur: Utilisateur.fromJson(
          json['utilisateur'] as Map<String, dynamic>,
        ),
        boutiques: (json['boutiques'] as List)
            .map((b) => Adhesion.fromJson(b as Map<String, dynamic>))
            .toList(),
      );

  final Jetons jetons;
  final Utilisateur utilisateur;
  final List<Adhesion> boutiques;
}

/// Appels à l'API SuguPredict v1 utilisés par l'application.
class ApiSugupredict {
  ApiSugupredict(this._client);

  final ClientApi _client;

  Map<String, dynamic> _json(dynamic donnees) =>
      donnees as Map<String, dynamic>;

  // --- Comptes (SP-10) ------------------------------------------------------------------

  Future<ResultatInscription> inscription({
    required String telephone,
    required String nomComplet,
    required String motDePasse,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'auth/inscription',
      data: {
        'telephone': telephone,
        'nom_complet': nomComplet,
        'mot_de_passe': motDePasse,
      },
      options: ClientApi.optionsPubliques(),
    );
    final d = _json(r.data);
    return ResultatInscription(
      statut: d['statut'] as String,
      message: d['message'] as String,
    );
  });

  Future<ReponseConnexion> verification({
    required String telephone,
    required String code,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'auth/verification',
      data: {'telephone': telephone, 'code': code},
      options: ClientApi.optionsPubliques(),
    );
    return ReponseConnexion.fromJson(_json(r.data));
  });

  Future<ReponseConnexion> connexion({
    required String telephone,
    required String motDePasse,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'auth/connexion',
      data: {'telephone': telephone, 'mot_de_passe': motDePasse},
      options: ClientApi.optionsPubliques(),
    );
    return ReponseConnexion.fromJson(_json(r.data));
  });

  /// Renvoie des jetons rattachés à la boutique choisie.
  Future<Jetons> choisirBoutique(String boutiqueId) =>
      _client.appel((dio) async {
        final r = await dio.post(
          'auth/boutique',
          data: {'boutique_id': boutiqueId},
        );
        return Jetons.fromJson(_json(r.data)['jetons'] as Map<String, dynamic>);
      });

  Future<Jetons> creerBoutique({
    required String nom,
    String adresse = '',
    String telephone = '',
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'boutiques',
      data: {'nom': nom, 'adresse': adresse, 'telephone': telephone},
    );
    return Jetons.fromJson(_json(r.data)['jetons'] as Map<String, dynamic>);
  });

  Future<Profil> moi() => _client.appel((dio) async {
    final r = await dio.get('moi');
    return Profil.fromJson(_json(r.data));
  });

  Future<Jetons> changerMotDePasse({
    required String ancien,
    required String nouveau,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'auth/mot-de-passe',
      data: {'ancien_mot_de_passe': ancien, 'nouveau_mot_de_passe': nouveau},
    );
    return Jetons.fromJson(_json(r.data));
  });

  Future<void> deconnexion(String rafraichissement) =>
      _client.appel((dio) async {
        await dio.post(
          'auth/deconnexion',
          data: {'rafraichissement': rafraichissement},
        );
      });

  // --- Employés (SP-12, SP-15) -------------------------------------------------------------

  Future<List<Employe>> employes() => _client.appel((dio) async {
    final r = await dio.get('membres', queryParameters: {'taille': 200});
    return (_json(r.data)['resultats'] as List)
        .map((e) => Employe.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  Future<Employe> ajouterEmploye({
    required String telephone,
    required String nomComplet,
    required Role role,
    String? motDePasseProvisoire,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'membres',
      data: {
        'telephone': telephone,
        'nom_complet': nomComplet,
        'role': role.name,
        'mot_de_passe_provisoire': ?motDePasseProvisoire,
      },
    );
    return Employe.fromJson(_json(r.data));
  });

  Future<Employe> modifierEmploye(String id, {Role? role, bool? actif}) =>
      _client.appel((dio) async {
        final r = await dio.patch(
          'membres/$id',
          data: {if (role != null) 'role': role.name, 'actif': ?actif},
        );
        return Employe.fromJson(_json(r.data));
      });

  // --- PIN (SP-14) -------------------------------------------------------------------------

  Future<void> definirPin(String pin) => _client.appel((dio) async {
    await dio.post('moi/pin', data: {'pin': pin});
  });

  // --- Catalogue (SP-20, SP-21, SP-22) -----------------------------------------------------

  Future<Map<String, dynamic>> creerCategorie({
    required String id,
    required String nom,
  }) => _client.appel((dio) async {
    final r = await dio.post('categories', data: {'id': id, 'nom': nom});
    return _json(r.data);
  });

  Future<Map<String, dynamic>> creerUnite({
    required String id,
    required String code,
    required String libelle,
    required bool decimale,
  }) => _client.appel((dio) async {
    final r = await dio.post(
      'unites',
      data: {'id': id, 'code': code, 'libelle': libelle, 'decimale': decimale},
    );
    return _json(r.data);
  });

  /// Création si `nouveau`, sinon modification partielle.
  Future<Map<String, dynamic>> enregistrerProduit(
    String id,
    Map<String, dynamic> champs, {
    required bool nouveau,
  }) => _client.appel((dio) async {
    final r = nouveau
        ? await dio.post('produits', data: {'id': id, ...champs})
        : await dio.patch('produits/$id', data: champs);
    return _json(r.data);
  });

  // --- Synchronisation (SP-60 à SP-62) -----------------------------------------------------

  Future<void> enregistrerAppareil({
    required String id,
    required String modele,
    required String versionApp,
  }) => _client.appel((dio) async {
    await dio.post(
      'appareils',
      data: {'id': id, 'modele': modele, 'version_app': versionApp},
    );
  });

  Future<Map<String, dynamic>> pousser(
    String appareilId,
    List<Map<String, dynamic>> operations,
  ) => _client.appel((dio) async {
    final r = await dio.post(
      'sync/push',
      data: {'appareil_id': appareilId, 'operations': operations},
    );
    return _json(r.data);
  });

  Future<Map<String, dynamic>> tirer(int depuis, {int limite = 500}) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'sync/pull',
          queryParameters: {'depuis': depuis, 'limite': limite},
        );
        return _json(r.data);
      });

  // --- Historique des ventes (SP-35, M10) ------------------------------------------------

  /// Ventes du jour [du] au jour [au] inclus (format AAAA-MM-JJ), les plus récentes d'abord.
  Future<List<VenteHistorique>> ventes({String? du, String? au}) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'ventes',
          queryParameters: {'du': ?du, 'au': ?au, 'taille': 200},
        );
        return (_json(r.data)['resultats'] as List)
            .map((v) => VenteHistorique.fromJson(v as Map<String, dynamic>))
            .toList();
      });

  // --- Sprint 4 : stock, inventaires, dépenses, rejets -------------------------------------

  List<Map<String, dynamic>> _resultats(dynamic donnees) =>
      (_json(donnees)['resultats'] as List).cast<Map<String, dynamic>>();

  /// SP-43 — Mouvements d'un produit, du plus récent au plus ancien.
  Future<List<Mouvement>> mouvements(String produitId) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'produits/$produitId/mouvements',
          queryParameters: {'taille': 200},
        );
        return _resultats(r.data).map(Mouvement.fromJson).toList();
      });

  Future<List<InventaireServeur>> inventaires() => _client.appel((dio) async {
    final r = await dio.get('inventaires', queryParameters: {'taille': 50});
    return _resultats(r.data).map(InventaireServeur.fromJson).toList();
  });

  Future<InventaireServeur> inventaire(String id) => _client.appel((dio) async {
    final r = await dio.get('inventaires/$id');
    return InventaireServeur.fromJson(_json(r.data));
  });

  Future<InventaireServeur> validerInventaire(String id) =>
      _client.appel((dio) async {
        final r = await dio.post('inventaires/$id/validation');
        return InventaireServeur.fromJson(_json(r.data));
      });

  Future<List<Depense>> depenses({required String du, required String au}) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'depenses',
          queryParameters: {'du': du, 'au': au, 'taille': 200},
        );
        return _resultats(r.data).map((j) => Depense.fromJson(j)).toList();
      });

  Future<List<Rejet>> rejets() => _client.appel((dio) async {
    final r = await dio.get('sync/rejets', queryParameters: {'taille': 100});
    return _resultats(r.data).map(Rejet.fromJson).toList();
  });

  // --- Sprint 5 : tableau de bord, caisse ------------------------------------------------

  /// SP-70 — Tableau de bord du jour (aujourd'hui par défaut).
  Future<TableauDeBord> tableauDeBord({String? jour}) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'rapports/tableau-de-bord',
          queryParameters: {'jour': ?jour},
        );
        return TableauDeBord.fromJson(_json(r.data));
      });

  /// SP-53 — Calcul de caisse du jour [jour] (AAAA-MM-JJ).
  Future<RapportCaisse> caisse(String jour) => _client.appel((dio) async {
    final r = await dio.get('caisse/$jour');
    return RapportCaisse.fromJson(_json(r.data));
  });

  /// Sprint 6 — Prévision de réapprovisionnement pour [couverture] jours.
  Future<Reapprovisionnement> reapprovisionnement({int couverture = 7}) =>
      _client.appel((dio) async {
        final r = await dio.get(
          'rapports/reapprovisionnement',
          queryParameters: {'couverture': couverture},
        );
        return Reapprovisionnement.fromJson(_json(r.data));
      });
}
