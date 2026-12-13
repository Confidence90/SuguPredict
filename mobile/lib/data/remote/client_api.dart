import 'package:dio/dio.dart';

import '../../core/erreurs.dart';
import '../../domain/modeles.dart';
import '../session/stockage_session.dart';

/// Client HTTP de l'API.
///
/// - ajoute le jeton d'accès à chaque requête (sauf celles marquées `public`) ;
/// - sur une réponse 401, renouvelle une fois le jeton d'accès avec le jeton de
///   rafraîchissement puis rejoue la requête ;
/// - si le renouvellement est refusé (membre désactivé, session révoquée), efface la
///   session et prévient l'application par [surSessionExpiree].
class ClientApi {
  ClientApi({
    required String urlBase,
    required this.stockage,
    HttpClientAdapter? adaptateur,
  }) {
    final options = BaseOptions(
      baseUrl: urlBase.endsWith('/') ? urlBase : '$urlBase/',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    );
    dio = Dio(options);
    // Instance sans intercepteur pour le renouvellement et le rejeu : évite les blocages
    // de la file d'intercepteurs.
    _dioBrut = Dio(options);
    if (adaptateur != null) {
      dio.httpClientAdapter = adaptateur;
      _dioBrut.httpClientAdapter = adaptateur;
    }
    dio.interceptors.add(
      QueuedInterceptorsWrapper(onRequest: _avantRequete, onError: _surErreur),
    );
  }

  late final Dio dio;
  late final Dio _dioBrut;
  final StockageSession stockage;

  /// Appelé quand la session ne peut plus être prolongée.
  void Function(String message)? surSessionExpiree;

  static const public = 'public';

  /// Options d'une requête sans authentification (inscription, connexion…).
  static Options optionsPubliques() => Options(extra: {public: true});

  Future<void> _avantRequete(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[public] != true) {
      final jetons = await stockage.lireJetons();
      if (jetons != null) {
        options.headers['Authorization'] = 'Bearer ${jetons.acces}';
      }
    }
    handler.next(options);
  }

  Future<void> _surErreur(
    DioException erreur,
    ErrorInterceptorHandler handler,
  ) async {
    final options = erreur.requestOptions;
    final estRefus = erreur.response?.statusCode == 401;
    if (!estRefus ||
        options.extra[public] == true ||
        options.extra['rejouee'] == true) {
      return handler.next(erreur);
    }

    final jetons = await stockage.lireJetons();
    if (jetons == null) return handler.next(erreur);

    final Jetons nouveaux;
    try {
      final reponse = await _dioBrut.post<Map<String, dynamic>>(
        'auth/rafraichir',
        data: {'rafraichissement': jetons.rafraichissement},
      );
      nouveaux = Jetons(
        acces: reponse.data!['acces'] as String,
        rafraichissement: jetons.rafraichissement,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await stockage.effacer();
        surSessionExpiree?.call(ErreurApi.depuisDio(e).message);
        return handler.next(e);
      }
      return handler.next(erreur);
    }

    await stockage.ecrireJetons(nouveaux);
    options
      ..headers['Authorization'] = 'Bearer ${nouveaux.acces}'
      ..extra['rejouee'] = true;
    try {
      return handler.resolve(await _dioBrut.fetch(options));
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  /// Exécute un appel et traduit les erreurs Dio en [ErreurApi].
  Future<T> appel<T>(Future<T> Function(Dio dio) requete) async {
    try {
      return await requete(dio);
    } on DioException catch (e) {
      throw ErreurApi.depuisDio(e);
    }
  }
}
