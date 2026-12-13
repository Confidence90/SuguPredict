import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../domain/rapports.dart';

/// Couleur de la série unique (validée contre les surfaces claire et sombre).
Color couleurSerie(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF338CED)
    : const Color(0xFF257DE0);

/// Ventes des derniers jours en colonnes : une seule série, donc pas de légende ; le montant
/// du dernier jour est écrit au-dessus de sa colonne, les autres s'affichent au toucher.
class GraphiqueJours extends StatelessWidget {
  const GraphiqueJours({super.key, required this.points, this.hauteur = 120});

  final List<PointJour> points;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maximum = points.fold(0, (m, p) => p.total > m ? p.total : m);
    final secondaire = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Semantics(
      label:
          'Ventes des ${points.length} derniers jours : '
          '${points.map((p) => '${jourSemaine(p.jour)} ${formaterFcfa(p.total)}').join(', ')}',
      excludeSemantics: true,
      child: SizedBox(
        height: hauteur + 40,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, p) in points.indexed)
              Expanded(
                child: Tooltip(
                  key: ValueKey('colonne-$i'),
                  triggerMode: TooltipTriggerMode.tap,
                  message:
                      '${jourSemaine(p.jour)} ${formaterDate(p.jour)}\n'
                      '${formaterFcfa(p.total)} · ${p.nombre} vente(s)',
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (i == points.length - 1)
                        Text(_court(p.total), style: secondaire, maxLines: 1),
                      const SizedBox(height: 2),
                      Container(
                        width: 20,
                        height: maximum == 0
                            ? 1
                            : (hauteur * p.total / maximum).clamp(1, hauteur),
                        decoration: BoxDecoration(
                          color: p.total == 0
                              ? theme.colorScheme.outlineVariant
                              : couleurSerie(context),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ),
                      Container(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      const SizedBox(height: 4),
                      Text(jourSemaine(p.jour, court: true), style: secondaire),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// « 12,5 k » au-dessus d'une colonne étroite ; le montant exact est dans l'infobulle.
String _court(int montant) {
  if (montant >= 1000000) {
    return '${(montant / 1000000).toStringAsFixed(1).replaceAll('.', ',')} M';
  }
  if (montant >= 1000) {
    return '${(montant / 1000).toStringAsFixed(1).replaceAll('.', ',')} k';
  }
  return '$montant';
}

const _jours = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche',
];

/// Jour de la semaine en français, sans dépendre des données de langue d'intl.
String jourSemaine(DateTime d, {bool court = false}) {
  final nom = _jours[d.weekday - 1];
  return court ? nom.substring(0, 3) : nom;
}
