import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../domain/recu.dart';

/// Les polices PDF standard ne couvrent que le jeu Latin-1 : on remplace le reste.
String _latin1(String texte) => texte
    .replaceAll('−', '-')
    .replaceAll(' ', ' ')
    .replaceAll('—', '-')
    .replaceAll('×', 'x')
    .replaceAll(RegExp(r'[^\x00-\xff]'), '?');

/// SP-34 — Reçu au format ticket (80 mm), sans police à embarquer.
Future<Uint8List> recuPdf(Recu recu) {
  final doc = pw.Document(title: 'Reçu ${recu.numero}');
  pw.Widget ligne(String gauche, String droite, {bool gras = false}) {
    final style = pw.TextStyle(
      fontSize: 9,
      fontWeight: gras ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: pw.Text(_latin1(gauche), style: style)),
        pw.Text(_latin1(droite), style: style),
      ],
    );
  }

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.roll80,
      margin: const pw.EdgeInsets.all(12),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            _latin1(recu.boutique),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            _latin1('Reçu ${recu.numero}\n${formaterDateHeure(recu.date)}'),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 9),
          ),
          if (recu.annule)
            pw.Text(
              'VENTE ANNULÉE',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
          pw.Divider(),
          for (final l in recu.lignes)
            ligne(
              '${formaterQuantite(l.quantite)} x ${l.libelle}',
              formaterFcfa(l.total),
            ),
          pw.Divider(),
          if (recu.remise > 0) ...[
            ligne('Sous-total', formaterFcfa(recu.totalBrut)),
            ligne('Remise', '-${formaterFcfa(recu.remise)}'),
          ],
          ligne('TOTAL', formaterFcfa(recu.totalNet), gras: true),
          if (recu.paye > 0)
            ligne('Payé (${recu.modeLibelle})', formaterFcfa(recu.paye)),
          if (recu.montantCredit > 0)
            ligne(
              'À crédit${recu.client == null ? '' : ' - ${recu.client}'}',
              formaterFcfa(recu.montantCredit),
            ),
          pw.SizedBox(height: 8),
          if (recu.caissier != null)
            pw.Text(
              _latin1('Servi par ${recu.caissier}'),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 8),
            ),
          pw.Text(
            'Merci de votre visite !',
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}

/// Partage par WhatsApp, SMS… : le texte seul, ou le PDF.
Future<void> partagerRecu(Recu recu, {required bool pdf}) async {
  if (!pdf) {
    await SharePlus.instance.share(ShareParams(text: recu.enTexte()));
    return;
  }
  final dossier = await getTemporaryDirectory();
  final fichier = File('${dossier.path}/recu-${recu.numero}.pdf');
  await fichier.writeAsBytes(await recuPdf(recu));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(fichier.path, mimeType: 'application/pdf')],
      subject: 'Reçu ${recu.numero}',
    ),
  );
}
