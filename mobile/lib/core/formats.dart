import 'package:intl/intl.dart';

const _espaceInsecable = ' ';

/// « 12 500 FCFA ». Les montants sont des entiers (ADR-004) ; l'espace insécable évite
/// qu'un montant soit coupé en fin de ligne.
String formaterFcfa(int montant) {
  final signe = montant < 0 ? '-' : '';
  final chiffres = montant.abs().toString();
  final groupes = <String>[];
  for (var fin = chiffres.length; fin > 0; fin -= 3) {
    groupes.insert(0, chiffres.substring(fin - 3 < 0 ? 0 : fin - 3, fin));
  }
  return '$signe${groupes.join(_espaceInsecable)}${_espaceInsecable}FCFA';
}

/// « 03/02/2027 10:41 ». Bamako est en UTC+0 toute l'année, sans heure d'été.
String formaterDateHeure(DateTime date) =>
    DateFormat('dd/MM/yyyy HH:mm').format(date.toUtc());

String formaterDate(DateTime date) =>
    DateFormat('dd/MM/yyyy').format(date.toUtc());

/// Même règle que le serveur : « 76 12 34 56 » → « +22376123456 ». Renvoie null si invalide.
String? normaliserTelephone(String saisie) {
  var brut = saisie.replaceAll(RegExp(r'[\s.\-()]'), '');
  if (brut.startsWith('00')) brut = '+${brut.substring(2)}';
  if (RegExp(r'^\d{8}$').hasMatch(brut)) brut = '+223$brut';
  return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(brut) ? brut : null;
}
