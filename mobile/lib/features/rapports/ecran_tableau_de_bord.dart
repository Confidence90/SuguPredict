import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/rapports.dart';
import '../../state/rapports.dart';
import 'graphique_jours.dart';

/// SP-70 — Tableau de bord du jour (M05 détaillé) : ventes comparées à la veille, bénéfice
/// estimé, 7 derniers jours, meilleurs produits, alertes de stock, dettes, caisse.
class EcranTableauDeBord extends ConsumerWidget {
  const EcranTableauDeBord({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tableau = ref.watch(tableauDeBordProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Tableau de bord')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(tableauDeBordProvider.future),
        child: switch (tableau) {
          AsyncData(:final value) => _Contenu(t: value),
          AsyncError(:final error) => ListView(
            children: [
              Card(
                key: const ValueKey('tableau-erreur'),
                margin: const EdgeInsets.all(16),
                child: ListTile(
                  leading: Icon(
                    estErreurReseau(error) ? Icons.cloud_off : Icons.error,
                  ),
                  title: Text(
                    estErreurReseau(error)
                        ? 'Hors ligne : le tableau de bord se calcule sur le serveur.'
                        : 'Lecture du tableau de bord impossible.',
                  ),
                  subtitle: const Text('Tirez vers le bas pour réessayer.'),
                ),
              ),
            ],
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _Contenu extends StatelessWidget {
  const _Contenu({required this.t});

  final TableauDeBord t;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final j = t.aujourdhui;
    final variation = variationPourcent(j.ventesTotal, t.hier.ventesTotal);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text("Aujourd'hui", style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _Chiffre(
                cle: 'ca-jour',
                titre: 'Ventes',
                valeur: formaterFcfa(j.ventesTotal),
                detail: [
                  '${j.ventesNombre} vente(s)',
                  if (variation != null)
                    '${variation >= 0 ? '+' : ''}$variation % / hier',
                ].join(' · '),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Chiffre(
                cle: 'benefice-jour',
                titre: 'Bénéfice estimé',
                valeur: formaterFcfa(j.beneficeEstime),
                detail: 'Marge ${formaterFcfa(j.margeBrute)}',
              ),
            ),
          ],
        ),
        if (j.remises > 0 || j.depenses > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Remises ${formaterFcfa(j.remises)} · dépenses ${formaterFcfa(j.depenses)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('7 derniers jours', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                GraphiqueJours(points: t.septJours),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Détail par jour'),
                  children: [
                    for (final p in t.septJours.reversed)
                      ListTile(
                        dense: true,
                        title: Text(
                          '${jourSemaine(p.jour)} ${formaterDate(p.jour)}',
                        ),
                        subtitle: Text('${p.nombre} vente(s)'),
                        trailing: Text(formaterFcfa(p.total)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (t.topProduits.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Meilleures ventes du jour', style: theme.textTheme.titleMedium),
          for (final p in t.topProduits)
            ListTile(
              dense: true,
              title: Text(p.nom),
              subtitle: Text('${formaterQuantite(p.quantite)} ${p.unite}'),
              trailing: Text(formaterFcfa(p.montant)),
            ),
        ],
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                key: const ValueKey('alertes-stock'),
                leading: Icon(
                  t.sousSeuil > 0 ? Icons.warning_amber : Icons.check_circle,
                ),
                title: Text(
                  t.sousSeuil == 0
                      ? 'Aucun produit sous le seuil'
                      : '${t.sousSeuil} produit(s) sous le seuil',
                ),
                subtitle: Text(
                  'Valeur du stock : ${formaterFcfa(t.valeurStock)}',
                ),
              ),
              for (final a in t.alertes.take(5))
                ListTile(
                  dense: true,
                  title: Text(a.nom),
                  trailing: Text(
                    '${formaterQuantite(a.quantite)} / ${formaterQuantite(a.seuil)} ${a.unite}',
                  ),
                ),
              ListTile(
                key: const ValueKey('dettes-total'),
                leading: const Icon(Icons.account_balance_wallet),
                title: Text('Dettes clients : ${formaterFcfa(t.dettesTotal)}'),
                subtitle: Text('${t.debiteurs} client(s) débiteur(s)'),
              ),
              ListTile(
                leading: Icon(t.caisseCloturee ? Icons.lock : Icons.lock_open),
                title: Text(
                  t.caisseCloturee
                      ? 'Caisse clôturée (écart ${formaterFcfa(t.ecartCaisse ?? 0)})'
                      : 'Caisse pas encore clôturée',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          t.avertissement,
          key: const ValueKey('avertissement'),
          style: theme.textTheme.bodySmall?.copyWith(
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _Chiffre extends StatelessWidget {
  const _Chiffre({
    required this.cle,
    required this.titre,
    required this.valeur,
    required this.detail,
  });

  final String cle;
  final String titre;
  final String valeur;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: ValueKey(cle),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titre, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valeur, style: theme.textTheme.titleLarge),
            ),
            Text(detail, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
