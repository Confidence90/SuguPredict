import '../core/formats.dart';
import '../core/quantites.dart';
import 'recu.dart';

/// SP-36 — Ticket ESC/POS pour imprimante thermique 58 mm (référence : Zjiang ZJ-5802LD).
///
/// 58 mm = 384 points = 32 caractères en police A. Le texte est envoyé en ASCII : les accents
/// sont retirés (« é » → « e »), car la table de caractères des imprimantes Zjiang varie d'un
/// lot à l'autre. Pas de commande de coupe : la ZJ-5802LD n'a pas de massicot.
const colonnesTicket = 32;

class _Esc {
  static const init = [0x1B, 0x40];
  static const tableAscii = [0x1B, 0x74, 0x00];
  static List<int> alignement(int n) => [0x1B, 0x61, n];
  static List<int> gras(bool actif) => [0x1B, 0x45, actif ? 1 : 0];

  /// GS ! : 0x00 normal, 0x01 double hauteur, 0x11 double largeur et hauteur.
  static List<int> taille(int n) => [0x1D, 0x21, n];
  static List<int> avance(int lignes) => [0x1B, 0x64, lignes];
}

const _gauche = 0, _centre = 1;

const _sansAccent = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'í': 'i',
  'ô': 'o',
  'ö': 'o',
  'ó': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ú': 'u',
  'ÿ': 'y',
  'ñ': 'n',
  'œ': 'oe',
  'æ': 'ae',
  'À': 'A',
  'Â': 'A',
  'Ä': 'A',
  'Ç': 'C',
  'É': 'E',
  'È': 'E',
  'Ê': 'E',
  'Ë': 'E',
  'Î': 'I',
  'Ï': 'I',
  'Ô': 'O',
  'Ö': 'O',
  'Ù': 'U',
  'Û': 'U',
  'Ü': 'U',
  'Œ': 'OE',
  '×': 'x',
  '—': '-',
  '–': '-',
  '’': "'",
  '‘': "'",
  '«': '"',
  '»': '"',
  '…': '...',
  ' ': ' ',
  ' ': ' ',
  '€': 'EUR',
};

/// Texte imprimable par n'importe quelle imprimante ESC/POS : ASCII seul.
String enAscii(String texte) {
  final b = StringBuffer();
  for (final r in texte.runes) {
    final c = String.fromCharCode(r);
    if (r >= 0x20 && r < 0x7F) {
      b.write(c);
    } else {
      b.write(_sansAccent[c] ?? '?');
    }
  }
  return b.toString();
}

/// Coupe [texte] en lignes de [largeur] caractères au plus, aux espaces si possible.
List<String> couper(String texte, [int largeur = colonnesTicket]) {
  final lignes = <String>[];
  var reste = texte.trim();
  while (reste.length > largeur) {
    var coupe = reste.lastIndexOf(' ', largeur);
    if (coupe <= 0) coupe = largeur;
    lignes.add(reste.substring(0, coupe).trimRight());
    reste = reste.substring(coupe).trimLeft();
  }
  if (reste.isNotEmpty || lignes.isEmpty) lignes.add(reste);
  return lignes;
}

/// [gauche] et [droite] sur une ligne, [droite] calé à droite.
String deuxColonnes(
  String gauche,
  String droite, [
  int largeur = colonnesTicket,
]) {
  final place = largeur - droite.length - 1;
  if (place < 1) return '$gauche\n${droite.padLeft(largeur)}';
  final g = gauche.length > place ? gauche.substring(0, place) : gauche;
  return '${g.padRight(place)} $droite';
}

/// Montant sans « FCFA » répété à chaque ligne : « 12 500 ».
String _montant(int m) => formaterFcfa(m).replaceAll(RegExp(r'\s*FCFA$'), '');

class _Ticket {
  final octets = <int>[];

  void cmd(List<int> c) => octets.addAll(c);
  void ligne([String texte = '']) {
    octets.addAll(enAscii(texte).codeUnits);
    octets.add(0x0A);
  }

  void separateur() => ligne('-' * colonnesTicket);
}

List<int> ticketEscPos(Recu r) {
  final t = _Ticket()
    ..cmd(_Esc.init)
    ..cmd(_Esc.tableAscii)
    ..cmd(_Esc.alignement(_centre))
    ..cmd(_Esc.gras(true));
  // Double largeur : 16 caractères par ligne pour le nom de la boutique.
  t.cmd(_Esc.taille(0x11));
  for (final l in couper(enAscii(r.boutique), colonnesTicket ~/ 2)) {
    t.ligne(l);
  }
  t
    ..cmd(_Esc.taille(0))
    ..cmd(_Esc.gras(false))
    ..ligne('Recu ${r.numero}')
    ..ligne(formaterDateHeure(r.date));
  if (r.annule) {
    t
      ..cmd(_Esc.gras(true))
      ..ligne('*** VENTE ANNULEE ***')
      ..cmd(_Esc.gras(false));
  }
  t
    ..cmd(_Esc.alignement(_gauche))
    ..separateur();
  for (final l in r.lignes) {
    for (final morceau in couper(enAscii(l.libelle))) {
      t.ligne(morceau);
    }
    t.ligne(
      deuxColonnes(
        '  ${formaterQuantite(l.quantite)} x ${_montant(l.prixUnitaire)}',
        _montant(l.total),
      ),
    );
  }
  t.separateur();
  if (r.remise > 0) {
    t
      ..ligne(deuxColonnes('Sous-total', _montant(r.totalBrut)))
      ..ligne(deuxColonnes('Remise', '-${_montant(r.remise)}'));
  }
  t
    ..cmd(_Esc.gras(true))
    ..cmd(_Esc.taille(0x01))
    ..ligne(deuxColonnes('TOTAL FCFA', _montant(r.totalNet)))
    ..cmd(_Esc.taille(0))
    ..cmd(_Esc.gras(false));
  if (r.paye > 0) {
    t.ligne(deuxColonnes('Paye (${r.modeLibelle})', _montant(r.paye)));
  }
  if (r.montantCredit > 0) {
    t.ligne(deuxColonnes('A credit', _montant(r.montantCredit)));
    if (r.client != null) t.ligne('Client : ${r.client}');
  }
  if (r.caissier != null) t.ligne('Servi par ${r.caissier}');
  t
    ..cmd(_Esc.alignement(_centre))
    ..ligne()
    ..ligne('Merci de votre visite !')
    ..cmd(_Esc.avance(4));
  return t.octets;
}

/// Page d'essai : vérifie la liaison et la largeur du papier.
List<int> pageEssaiEscPos(String nomImprimante) {
  final t = _Ticket()
    ..cmd(_Esc.init)
    ..cmd(_Esc.tableAscii)
    ..cmd(_Esc.alignement(_centre))
    ..cmd(_Esc.gras(true))
    ..ligne('SuguPredict')
    ..cmd(_Esc.gras(false))
    ..ligne('Page d\'essai')
    ..ligne(nomImprimante)
    ..cmd(_Esc.alignement(_gauche))
    ..ligne('1234567890' * 3 + '12')
    ..ligne(deuxColonnes('Gauche', 'Droite'))
    ..cmd(_Esc.alignement(_centre))
    ..ligne('Imprimante prete.')
    ..cmd(_Esc.avance(4));
  return t.octets;
}
