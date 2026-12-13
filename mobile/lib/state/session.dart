import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/erreurs.dart';
import '../data/remote/api_sugupredict.dart';
import '../data/session/stockage_session.dart';
import '../domain/etat_session.dart';
import 'fournisseurs.dart';

final sessionProvider = NotifierProvider<SessionNotifier, EtatSession>(
  SessionNotifier.new,
);

/// Pilote la session : démarrage, connexion, choix de la boutique, déconnexion.
class SessionNotifier extends Notifier<EtatSession> {
  @override
  EtatSession build() {
    Future.microtask(demarrer);
    return const Demarrage();
  }

  ApiSugupredict get _api => ref.read(apiProvider);
  StockageSession get _stockage => ref.read(stockageSessionProvider);

  /// Au lancement : reprend la session enregistrée. Sans réseau, on utilise le dernier profil
  /// connu pour que la boutique reste utilisable hors ligne.
  Future<void> demarrer() async {
    final jetons = await _stockage.lireJetons();
    if (jetons == null) {
      state = const Deconnecte();
      return;
    }
    try {
      await _chargerProfil();
    } on ErreurApi catch (e) {
      final cache = await _stockage.lireProfil();
      if (e.estReseau && cache != null && cache.membre != null) {
        state = MembreConnecte(cache, horsLigne: true);
      } else if (state is Demarrage) {
        await _stockage.effacer();
        state = const Deconnecte();
      }
    }
  }

  Future<ResultatInscription> inscription({
    required String telephone,
    required String nomComplet,
    required String motDePasse,
  }) => _api.inscription(
    telephone: telephone,
    nomComplet: nomComplet,
    motDePasse: motDePasse,
  );

  Future<void> verification({
    required String telephone,
    required String code,
  }) async {
    await _apresConnexion(
      await _api.verification(telephone: telephone, code: code),
    );
  }

  Future<void> connexion({
    required String telephone,
    required String motDePasse,
  }) async {
    await _apresConnexion(
      await _api.connexion(telephone: telephone, motDePasse: motDePasse),
    );
  }

  Future<void> _apresConnexion(ReponseConnexion reponse) async {
    await _stockage.ecrireJetons(reponse.jetons);
    state = UtilisateurConnecte(
      utilisateur: reponse.utilisateur,
      boutiques: reponse.boutiques,
    );
    // Une seule boutique : on l'ouvre directement, sauf si le mot de passe doit être changé.
    if (reponse.boutiques.length == 1 &&
        !reponse.utilisateur.doitChangerMotDePasse) {
      await choisirBoutique(reponse.boutiques.single.boutiqueId);
    }
  }

  Future<void> choisirBoutique(String boutiqueId) async {
    await _stockage.ecrireJetons(await _api.choisirBoutique(boutiqueId));
    await _chargerProfil();
  }

  Future<void> creerBoutique({
    required String nom,
    String adresse = '',
    String telephone = '',
  }) async {
    await _stockage.ecrireJetons(
      await _api.creerBoutique(
        nom: nom,
        adresse: adresse,
        telephone: telephone,
      ),
    );
    await _chargerProfil();
  }

  Future<void> changerMotDePasse({
    required String ancien,
    required String nouveau,
  }) async {
    await _stockage.ecrireJetons(
      await _api.changerMotDePasse(ancien: ancien, nouveau: nouveau),
    );
    switch (state) {
      case MembreConnecte():
        await _chargerProfil();
      case UtilisateurConnecte(:final utilisateur, :final boutiques):
        state = UtilisateurConnecte(
          utilisateur: utilisateur.avecMotDePasseChange(),
          boutiques: boutiques,
        );
        if (boutiques.length == 1) {
          await choisirBoutique(boutiques.single.boutiqueId);
        }
      default:
        break;
    }
  }

  Future<void> deconnexion() async {
    final jetons = await _stockage.lireJetons();
    try {
      if (jetons != null) await _api.deconnexion(jetons.rafraichissement);
    } on ErreurApi {
      // Hors ligne : la session locale est quand même fermée.
    }
    await _stockage.effacer();
    state = const Deconnecte();
  }

  /// Appelé par le client HTTP quand le serveur refuse de prolonger la session
  /// (employé désactivé, boutique suspendue, session révoquée).
  void sessionExpiree(String message) {
    state = Deconnecte(message: message);
  }

  Future<void> _chargerProfil() async {
    final profil = await _api.moi();
    if (profil.membre == null) {
      // Jeton sans boutique : on redemande la connexion pour récupérer la liste des boutiques.
      await _stockage.effacer();
      state = const Deconnecte();
      return;
    }
    await _stockage.ecrireProfil(profil);
    state = MembreConnecte(profil);
  }
}
