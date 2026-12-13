import '../core/formats.dart';
import '../core/quantites.dart';

class LigneRecu {
  const LigneRecu({
    required this.libelle,
    required this.quantite,
    required this.prixUnitaire,
    required this.total,
    this.produitId,
  });

  final String libelle;

  /// Connu pour les ventes : sert à rétablir le stock d'une annulation hors ligne.
  final String? produitId;

  /// En millièmes.
  final int quantite;
  final int prixUnitaire;
  final int total;
}

/// SP-34 — Contenu d'un reçu : numéro unique, date, articles, total, mode de règlement.
class Recu {
  const Recu({
    required this.boutique,
    required this.numero,
    required this.date,
    required this.lignes,
    required this.totalBrut,
    required this.remise,
    required this.totalNet,
    required this.paye,
    required this.modeLibelle,
    this.montantCredit = 0,
    this.client,
    this.caissier,
    this.annule = false,
  });

  final String boutique;
  final String numero;
  final DateTime date;
  final List<LigneRecu> lignes;
  final int totalBrut;
  final int remise;
  final int totalNet;
  final int paye;
  final String modeLibelle;
  final int montantCredit;
  final String? client;
  final String? caissier;
  final bool annule;

  /// Version texte, pour un partage par SMS ou WhatsApp.
  String enTexte() {
    final b = StringBuffer()
      ..writeln(boutique)
      ..writeln('Reçu $numero — ${formaterDateHeure(date)}');
    if (annule) b.writeln('*** VENTE ANNULÉE ***');
    b.writeln('');
    for (final l in lignes) {
      b.writeln(
        '${formaterQuantite(l.quantite)} × ${l.libelle} : ${formaterFcfa(l.total)}',
      );
    }
    b.writeln('');
    if (remise > 0) {
      b
        ..writeln('Sous-total : ${formaterFcfa(totalBrut)}')
        ..writeln('Remise : -${formaterFcfa(remise)}');
    }
    b.writeln('TOTAL : ${formaterFcfa(totalNet)}');
    if (paye > 0) b.writeln('Payé ($modeLibelle) : ${formaterFcfa(paye)}');
    if (montantCredit > 0) {
      b.writeln(
        'À crédit${client == null ? '' : ' ($client)'} : ${formaterFcfa(montantCredit)}',
      );
    }
    if (caissier != null) b.writeln('Servi par $caissier');
    b.write('Merci de votre visite !');
    return b.toString();
  }
}
