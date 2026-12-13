import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../state/gestion.dart';
import '../../state/rapports.dart';

/// M05 — Résumé du jour en tête de l'accueil du gérant (SP-70). Hors ligne, les alertes de
/// stock et les dettes viennent de la base du téléphone ; les ventes attendent le réseau.
class CarteAujourdhui extends ConsumerWidget {
  const CarteAujourdhui({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tableau = ref.watch(tableauDeBordProvider);
    final t = tableau.value;
    final sousSeuilLocal =
        ref.watch(etatStockProvider).value?.nombreSousSeuil ?? 0;
    final dettesLocales =
        (ref.watch(debiteursProvider(false)).value ?? const []).fold(
          0,
          (s, c) => s + c.solde,
        );
    final lignes = <(String, String, String)>[
      (
        'Ventes du jour',
        t == null
            ? (tableau.hasError ? 'Hors ligne' : '…')
            : formaterFcfa(t.aujourdhui.ventesTotal),
        'ventes',
      ),
      (
        'Bénéfice estimé',
        t == null ? '—' : formaterFcfa(t.aujourdhui.beneficeEstime),
        'benefice',
      ),
      (
        'Sous le seuil',
        '${t?.sousSeuil ?? sousSeuilLocal} produit(s)',
        'seuil',
      ),
      (
        'Dettes clients',
        formaterFcfa(t?.dettesTotal ?? dettesLocales),
        'dettes',
      ),
    ];
    return Card(
      key: const ValueKey('carte-aujourdhui'),
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(Routes.tableauDeBord),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Aujourd'hui",
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 4),
              for (final (titre, valeur, cle) in lignes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(child: Text(titre)),
                      Text(
                        valeur,
                        key: ValueKey('aujourdhui-$cle'),
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
              Text(
                'Estimation de gestion',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
