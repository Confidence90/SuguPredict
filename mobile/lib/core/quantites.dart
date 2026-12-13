/// Quantités en millièmes d'unité (entiers) : 2,5 kg = 2500. Aucun flottant n'intervient dans
/// les calculs de stock ou de montant (ADR-004).
library;

const millieme = 1000;

/// « 2.500 » ou « 2,5 » → 2500. Renvoie null si la saisie n'est pas une quantité valide.
int? lireQuantite(String texte) {
  final brut = texte.trim().replaceAll(',', '.');
  final m = RegExp(r'^(-?)(\d+)(?:\.(\d{1,3}))?$').firstMatch(brut);
  if (m == null) return null;
  final entier = int.parse(m.group(2)!);
  final decimales = (m.group(3) ?? '').padRight(3, '0');
  final valeur = entier * millieme + int.parse(decimales);
  return m.group(1) == '-' ? -valeur : valeur;
}

/// 2500 → « 2.500 » : format attendu par l'API.
String quantiteApi(int milliemes) {
  final signe = milliemes < 0 ? '-' : '';
  final v = milliemes.abs();
  return '$signe${v ~/ millieme}.${(v % millieme).toString().padLeft(3, '0')}';
}

/// 2500 → « 2,5 » ; 3000 → « 3 » : format affiché.
String formaterQuantite(int milliemes) {
  final signe = milliemes < 0 ? '-' : '';
  final v = milliemes.abs();
  final reste = v % millieme;
  if (reste == 0) return '$signe${v ~/ millieme}';
  final decimales = reste
      .toString()
      .padLeft(3, '0')
      .replaceAll(RegExp(r'0+$'), '');
  return '$signe${v ~/ millieme},$decimales';
}

/// Total d'une ligne arrondi au franc, demi vers le haut, comme le serveur.
int totalLigne(int milliemes, int prixUnitaire) {
  final produit = milliemes * prixUnitaire;
  final quotient = produit ~/ millieme;
  final reste = produit % millieme;
  return reste * 2 >= millieme ? quotient + 1 : quotient;
}
