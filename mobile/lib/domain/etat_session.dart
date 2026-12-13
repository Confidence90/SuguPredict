import 'modeles.dart';

/// État de la session, piloté par SessionNotifier ; le routeur s'en sert pour choisir l'écran.
sealed class EtatSession {
  const EtatSession();
}

/// Lecture de la session enregistrée au démarrage de l'application.
class Demarrage extends EtatSession {
  const Demarrage();
}

class Deconnecte extends EtatSession {
  const Deconnecte({this.message});

  /// Message à afficher sur l'écran de connexion (ex. session expirée).
  final String? message;
}

/// Personne connectée, sans boutique choisie.
class UtilisateurConnecte extends EtatSession {
  const UtilisateurConnecte({
    required this.utilisateur,
    required this.boutiques,
  });

  final Utilisateur utilisateur;
  final List<Adhesion> boutiques;
}

/// Personne connectée et rattachée à une boutique, avec son rôle.
class MembreConnecte extends EtatSession {
  const MembreConnecte(this.profil, {this.horsLigne = false});

  final Profil profil;

  /// Vrai si le profil vient du téléphone faute de réseau au démarrage.
  final bool horsLigne;

  Utilisateur get utilisateur => profil.utilisateur;
  Boutique get boutique => profil.boutique!;
  Membre get membre => profil.membre!;

  bool peut(String action) => profil.permissions.contains(action);
}
