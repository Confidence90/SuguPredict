import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/app/routeur.dart';
import 'package:sugupredict/domain/etat_session.dart';
import 'package:sugupredict/domain/modeles.dart';

import 'outils.dart';

void main() {
  const adhesion = Adhesion(
    boutiqueId: 'b1',
    boutiqueNom: 'Alimentation Awa',
    membreId: 'm1',
    role: Role.gerant,
  );

  test('au démarrage, seul l’écran de démarrage est permis', () {
    expect(redirection(const Demarrage(), Routes.accueil), Routes.demarrage);
    expect(redirection(const Demarrage(), Routes.demarrage), isNull);
  });

  test('déconnecté : écrans publics seulement', () {
    const s = Deconnecte();
    expect(redirection(s, Routes.connexion), isNull);
    expect(redirection(s, Routes.inscription), isNull);
    expect(redirection(s, Routes.attenteActivation), isNull);
    expect(redirection(s, Routes.accueil), Routes.connexion);
    expect(redirection(s, Routes.employes), Routes.connexion);
  });

  test('connecté sans boutique : création ou choix de boutique', () {
    const sansBoutique = UtilisateurConnecte(
      utilisateur: utilisateurTest,
      boutiques: [],
    );
    expect(redirection(sansBoutique, Routes.accueil), Routes.creationBoutique);
    expect(
      redirection(sansBoutique, Routes.choixBoutique),
      Routes.creationBoutique,
    );
    expect(redirection(sansBoutique, Routes.creationBoutique), isNull);

    const avecBoutiques = UtilisateurConnecte(
      utilisateur: utilisateurTest,
      boutiques: [adhesion, adhesion],
    );
    expect(redirection(avecBoutiques, Routes.accueil), Routes.choixBoutique);
    expect(redirection(avecBoutiques, Routes.choixBoutique), isNull);
    expect(redirection(avecBoutiques, Routes.creationBoutique), isNull);
  });

  test('mot de passe provisoire : changement obligatoire avant tout', () {
    final provisoire = Utilisateur(
      id: 'u2',
      telephone: '+22365001122',
      nomComplet: 'Moussa',
      estVerifie: true,
      doitChangerMotDePasse: true,
    );
    final s = UtilisateurConnecte(
      utilisateur: provisoire,
      boutiques: const [adhesion],
    );
    expect(redirection(s, Routes.choixBoutique), Routes.motDePasse);
    expect(redirection(s, Routes.motDePasse), isNull);
    final m = MembreConnecte(
      profilTest(Role.caissier, utilisateur: provisoire),
    );
    expect(redirection(m, Routes.accueil), Routes.motDePasse);
  });

  test('membre : renvoyé vers l’accueil depuis les écrans de connexion', () {
    final s = MembreConnecte(profilTest(Role.caissier));
    for (final r in [
      Routes.connexion,
      Routes.demarrage,
      Routes.choixBoutique,
      Routes.motDePasse,
    ]) {
      expect(redirection(s, r), Routes.accueil, reason: r);
    }
    expect(redirection(s, Routes.accueil), isNull);
  });

  test('SP-13 : seul le gérant ouvre les employés', () {
    expect(
      redirection(MembreConnecte(profilTest(Role.gerant)), Routes.employes),
      isNull,
    );
    expect(
      redirection(MembreConnecte(profilTest(Role.gerant)), Routes.ajoutEmploye),
      isNull,
    );
    for (final role in [Role.caissier, Role.magasinier, Role.comptable]) {
      final s = MembreConnecte(profilTest(role));
      expect(
        redirection(s, Routes.employes),
        Routes.accueil,
        reason: role.name,
      );
      expect(
        redirection(s, Routes.ajoutEmploye),
        Routes.accueil,
        reason: role.name,
      );
    }
  });
}
