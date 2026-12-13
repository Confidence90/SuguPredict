import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/etat_session.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/state/fournisseurs.dart';
import 'package:sugupredict/state/session.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

Future<EtatSession> attendreFinDemarrage(ProviderContainer c) async {
  for (var i = 0; i < 50 && c.read(sessionProvider) is Demarrage; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  return c.read(sessionProvider);
}

void main() {
  late MockApi api;
  late StockageMemoire stockage;

  ProviderContainer conteneur() {
    final c = ProviderContainer.test(
      overrides: [
        apiProvider.overrideWithValue(api),
        stockageSessionProvider.overrideWithValue(stockage),
      ],
    );
    c.read(sessionProvider);
    return c;
  }

  setUp(() {
    api = MockApi();
    stockage = StockageMemoire();
  });

  test('sans session enregistrée : déconnecté', () async {
    final c = conteneur();
    expect(await attendreFinDemarrage(c), isA<Deconnecte>());
  });

  test(
    'session enregistrée : le profil est rechargé et mis en cache',
    () async {
      stockage.jetons = jetonsTest;
      when(() => api.moi()).thenAnswer((_) async => profilTest(Role.caissier));

      final etat = await attendreFinDemarrage(conteneur());

      expect(etat, isA<MembreConnecte>());
      expect((etat as MembreConnecte).horsLigne, isFalse);
      expect(stockage.profil!.membre!.role, Role.caissier);
    },
  );

  test(
    'hors ligne au démarrage : le dernier profil connu ouvre la boutique',
    () async {
      stockage
        ..jetons = jetonsTest
        ..profil = profilTest(Role.gerant);
      when(() => api.moi())
          .thenThrow(ErreurApi(ErreurApi.codeReseau, 'Pas de connexion'));

      final etat = await attendreFinDemarrage(conteneur());

      expect(etat, isA<MembreConnecte>());
      expect((etat as MembreConnecte).horsLigne, isTrue);
      expect(etat.peut('membres.gerer'), isTrue);
    },
  );

  test(
    'session refusée par le serveur au démarrage : on se reconnecte',
    () async {
      stockage
        ..jetons = jetonsTest
        ..profil = profilTest(Role.gerant);
      when(() => api.moi())
          .thenThrow(ErreurApi('membre_inactif', 'Accès retiré', statut: 401));

      expect(await attendreFinDemarrage(conteneur()), isA<Deconnecte>());
      expect(stockage.jetons, isNull);
    },
  );

  test(
    'connexion avec une seule boutique : elle est ouverte directement',
    () async {
      final c = conteneur();
      await attendreFinDemarrage(c);
      when(
        () => api.connexion(
          telephone: any(named: 'telephone'),
          motDePasse: any(named: 'motDePasse'),
        ),
      ).thenAnswer(
        (_) async => const ReponseConnexion(
          jetons: jetonsTest,
          utilisateur: utilisateurTest,
          boutiques: [
            Adhesion(
              boutiqueId: 'b1',
              boutiqueNom: 'Alimentation Awa',
              membreId: 'm1',
              role: Role.gerant,
            ),
          ],
        ),
      );
      const jetonsBoutique = Jetons(
        acces: 'acces-boutique',
        rafraichissement: 'r-boutique',
      );
      when(() => api.choisirBoutique('b1'))
          .thenAnswer((_) async => jetonsBoutique);
      when(() => api.moi()).thenAnswer((_) async => profilTest(Role.gerant));

      await c
          .read(sessionProvider.notifier)
          .connexion(telephone: '+22376123456', motDePasse: 'x');

      expect(c.read(sessionProvider), isA<MembreConnecte>());
      expect(stockage.jetons!.acces, 'acces-boutique');
    },
  );

  test('connexion sans boutique : il faut en créer une', () async {
    final c = conteneur();
    await attendreFinDemarrage(c);
    when(
      () => api.connexion(
        telephone: any(named: 'telephone'),
        motDePasse: any(named: 'motDePasse'),
      ),
    ).thenAnswer(
      (_) async => const ReponseConnexion(
        jetons: jetonsTest,
        utilisateur: utilisateurTest,
        boutiques: [],
      ),
    );

    await c
        .read(sessionProvider.notifier)
        .connexion(telephone: '+22376123456', motDePasse: 'x');

    final etat = c.read(sessionProvider);
    expect(etat, isA<UtilisateurConnecte>());
    expect((etat as UtilisateurConnecte).boutiques, isEmpty);
    verifyNever(() => api.choisirBoutique(any()));
  });

  test(
    'déconnexion hors ligne : la session locale est quand même fermée',
    () async {
      stockage.jetons = jetonsTest;
      when(() => api.moi()).thenAnswer((_) async => profilTest(Role.caissier));
      when(() => api.deconnexion(any()))
          .thenThrow(ErreurApi(ErreurApi.codeReseau, 'Pas de connexion'));
      final c = conteneur();
      await attendreFinDemarrage(c);

      await c.read(sessionProvider.notifier).deconnexion();

      expect(c.read(sessionProvider), isA<Deconnecte>());
      expect(stockage.jetons, isNull);
      expect(stockage.profil, isNull);
    },
  );
}
