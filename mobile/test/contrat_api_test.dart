/// Test de contrat contre un vrai backend SuguPredict.
///
/// Ignoré par défaut. Pour le lancer, démarrer l'API puis :
///   flutter test test/contrat_api_test.dart \
///     --dart-define=API_CONTRAT=http://localhost:8000/api/v1 \
///     --dart-define=GERANT_TELEPHONE=+22376000001 --dart-define=GERANT_MDP=…
/// Le gérant doit exister, être activé et n'avoir aucune boutique.
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/remote/client_api.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';

const _url = String.fromEnvironment('API_CONTRAT');
const _telephone = String.fromEnvironment('GERANT_TELEPHONE');
const _motDePasse = String.fromEnvironment('GERANT_MDP');

void main() {
  test(
    'parcours gérant puis caissier sur le vrai serveur',
    () async {
      final stockage = StockageMemoire();
      final api = ApiSugupredict(ClientApi(urlBase: _url, stockage: stockage));

      // Connexion du gérant (activé à la main, sans boutique).
      final connexion = await api.connexion(
        telephone: _telephone,
        motDePasse: _motDePasse,
      );
      expect(connexion.boutiques, isEmpty);
      stockage.jetons = connexion.jetons;

      // Création de la boutique : jetons rattachés à la boutique.
      stockage.jetons = await api.creerBoutique(
        nom: 'Boutique contrat',
        adresse: 'Bamako',
      );
      final profil = await api.moi();
      expect(profil.membre!.role, Role.gerant);
      expect(profil.boutique!.nom, 'Boutique contrat');
      expect(profil.boutique!.finEssai, isNotNull);
      expect(profil.permissions, contains('membres.gerer'));

      // Ajout d'un caissier.
      final numero = '+2236${Random().nextInt(9000000) + 1000000}';
      final caissier = await api.ajouterEmploye(
        telephone: numero,
        nomComplet: 'Caissier contrat',
        role: Role.caissier,
        motDePasseProvisoire: 'Provisoire-2027',
      );
      expect(caissier.prefixeRecu, 'C1');
      expect((await api.employes()).map((e) => e.id), contains(caissier.id));

      // Le caissier se connecte et doit changer son mot de passe.
      final c = await api.connexion(
        telephone: numero,
        motDePasse: 'Provisoire-2027',
      );
      expect(c.utilisateur.doitChangerMotDePasse, isTrue);
      expect(c.boutiques.single.role, Role.caissier);
      final jetonsGerant = stockage.jetons!;
      stockage.jetons = c.jetons;
      stockage.jetons = await api.choisirBoutique(
        c.boutiques.single.boutiqueId,
      );
      stockage.jetons = await api.changerMotDePasse(
        ancien: 'Provisoire-2027',
        nouveau: 'Caissier-Sugu-77',
      );
      final profilCaissier = await api.moi();
      expect(profilCaissier.utilisateur.doitChangerMotDePasse, isFalse);
      expect(profilCaissier.permissions, isNot(contains('membres.gerer')));

      // SP-13 côté serveur : le caissier ne peut pas lister les employés.
      await expectLater(
        api.employes(),
        throwsA(
          isA<ErreurApi>().having((e) => e.code, 'code', 'permission_refusee'),
        ),
      );

      // SP-15 : le gérant désactive le caissier.
      stockage.jetons = jetonsGerant;
      final desactive = await api.modifierEmploye(caissier.id, actif: false);
      expect(desactive.actif, isFalse);
    },
    skip: _url.isEmpty
        ? 'Définir --dart-define=API_CONTRAT pour lancer ce test.'
        : false,
  );
}
