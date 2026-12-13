import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/data/remote/client_api.dart';
import 'package:sugupredict/data/session/stockage_session.dart';
import 'package:sugupredict/domain/modeles.dart';

/// Faux serveur : répond selon le chemin et garde la trace des requêtes reçues.
class FauxServeur implements HttpClientAdapter {
  FauxServeur(this.repondre);

  final (int, Map<String, dynamic>) Function(RequestOptions options) repondre;
  final requetes = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) async {
    requetes.add(options);
    final (statut, corps) = repondre(options);
    return ResponseBody.fromString(
      jsonEncode(corps),
      statut,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late StockageMemoire stockage;

  setUp(() {
    stockage = StockageMemoire()
      ..jetons = const Jetons(
        acces: 'ancien',
        rafraichissement: 'rafraichissement',
      );
  });

  test('ajoute le jeton d’accès, sauf aux requêtes publiques', () async {
    final serveur = FauxServeur((_) => (200, {}));
    final client = ClientApi(
      urlBase: 'https://api.test/api/v1',
      stockage: stockage,
      adaptateur: serveur,
    );

    await client.dio.get('moi');
    await client.dio.post(
      'auth/connexion',
      options: ClientApi.optionsPubliques(),
    );

    expect(serveur.requetes[0].headers['Authorization'], 'Bearer ancien');
    expect(serveur.requetes[1].headers.containsKey('Authorization'), isFalse);
  });

  test('sur 401, renouvelle le jeton puis rejoue la requête', () async {
    final serveur = FauxServeur((o) {
      if (o.path.endsWith('auth/rafraichir')) {
        return (200, {'acces': 'nouveau'});
      }
      final autorise = o.headers['Authorization'] == 'Bearer nouveau';
      return autorise
          ? (200, {'ok': true})
          : (
              401,
              {
                'code': 'authentification_echouee',
                'message': 'Expiré',
                'champs': {},
              },
            );
    });
    final client = ClientApi(
      urlBase: 'https://api.test/api/v1',
      stockage: stockage,
      adaptateur: serveur,
    );

    final reponse = await client.dio.get('moi');

    expect(reponse.data, {'ok': true});
    expect(serveur.requetes.map((r) => r.path).toList(), [
      'moi',
      'auth/rafraichir',
      'moi',
    ]);
    expect(stockage.jetons!.acces, 'nouveau');
    expect(stockage.jetons!.rafraichissement, 'rafraichissement');
  });

  test(
    'si le renouvellement est refusé, la session est effacée et signalée',
    () async {
      final serveur = FauxServeur(
        (o) => (
          401,
          {
            'code': 'membre_inactif',
            'message': 'Votre accès a été retiré.',
            'champs': {},
          },
        ),
      );
      final client = ClientApi(
        urlBase: 'https://api.test/api/v1',
        stockage: stockage,
        adaptateur: serveur,
      );
      String? signale;
      client.surSessionExpiree = (message) => signale = message;

      await expectLater(
        client.appel((dio) => dio.get('moi')),
        throwsA(
          isA<ErreurApi>().having((e) => e.code, 'code', 'membre_inactif'),
        ),
      );
      expect(signale, 'Votre accès a été retiré.');
      expect(stockage.jetons, isNull);
    },
  );

  test('traduit les erreurs de l’API et du réseau', () async {
    final serveur = FauxServeur(
      (_) => (
        400,
        {
          'code': 'donnees_invalides',
          'message': 'Certaines données sont invalides.',
          'champs': {
            'telephone': ['Numéro de téléphone invalide.'],
          },
        },
      ),
    );
    final client = ClientApi(
      urlBase: 'https://api.test/api/v1',
      stockage: stockage,
      adaptateur: serveur,
    );

    try {
      await client.appel(
        (dio) =>
            dio.post('auth/inscription', options: ClientApi.optionsPubliques()),
      );
      fail('erreur attendue');
    } on ErreurApi catch (e) {
      expect(e.code, 'donnees_invalides');
      expect(e.champ('telephone'), 'Numéro de téléphone invalide.');
    }

    final reseau = ErreurApi.depuisDio(
      DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'hors ligne',
      ),
    );
    expect(reseau.estReseau, isTrue);
    expect(reseau.message, contains('Pas de connexion'));
  });
}
