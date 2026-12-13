import 'package:dio/dio.dart';

/// Erreur renvoyée par l'API au format {code, message, champs} (docs/conception/05-api.md),
/// ou erreur réseau traduite pour l'utilisateur.
class ErreurApi implements Exception {
  ErreurApi(this.code, this.message, {this.champs = const {}, this.statut});

  factory ErreurApi.depuisDio(DioException e) {
    final donnees = e.response?.data;
    if (donnees is Map && donnees['code'] is String) {
      return ErreurApi(
        donnees['code'] as String,
        (donnees['message'] as String?) ?? 'Erreur.',
        champs:
            (donnees['champs'] as Map?)?.cast<String, dynamic>() ?? const {},
        statut: e.response?.statusCode,
      );
    }
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return ErreurApi(
          codeReseau,
          'Pas de connexion au serveur. Vérifiez votre réseau.',
        );
      default:
        return ErreurApi(
          'inconnue',
          'Une erreur inattendue est survenue.',
          statut: e.response?.statusCode,
        );
    }
  }

  static const codeReseau = 'reseau';

  final String code;
  final String message;
  final Map<String, dynamic> champs;
  final int? statut;

  bool get estReseau => code == codeReseau;

  /// Premier message d'erreur d'un champ du formulaire, s'il y en a un.
  String? champ(String nom) {
    final valeur = champs[nom];
    if (valeur is List && valeur.isNotEmpty) return valeur.first.toString();
    if (valeur is String) return valeur;
    return null;
  }

  @override
  String toString() => 'ErreurApi($code, $message)';
}
