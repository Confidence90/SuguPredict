import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/rapports.dart';
import '../../state/rapports.dart';

/// Sprint 6 — « À commander » : première prévision de réapprovisionnement, calculée sur le
/// serveur à partir des ventes des 4 dernières semaines. C'est une estimation, pas une
/// commande automatique.
class EcranACommander extends ConsumerStatefulWidget {
  const EcranACommander({super.key});

  static const couvertures = [7, 14, 30];

  @override
  ConsumerState<EcranACommander> createState() => _EcranACommanderState();
}

class _EcranACommanderState extends ConsumerState<EcranACommander> {
  var _couverture = EcranACommander.couvertures.first;
  var _tout = false;

  @override
  Widget build(BuildContext context) {
    final prevision = ref.watch(reapprovisionnementProvider(_couverture));
    return Scaffold(
      appBar: AppBar(title: const Text('À commander')),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.refresh(reapprovisionnementProvider(_couverture).future),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Stock pour'),
                  for (final c in EcranACommander.couvertures)
                    ChoiceChip(
                      key: ValueKey('couverture-$c'),
                      label: Text('$c jours'),
                      selected: c == _couverture,
                      onSelected: (_) => setState(() => _couverture = c),
                    ),
                ],
              ),
            ),
            ...switch (prevision) {
              AsyncData(:final value) => _contenu(context, value),
              AsyncError(:final error) => [
                Card(
                  key: const ValueKey('commandes-erreur'),
                  margin: const EdgeInsets.all(16),
                  child: ListTile(
                    leading: Icon(
                      estErreurReseau(error) ? Icons.cloud_off : Icons.error,
                    ),
                    title: Text(
                      estErreurReseau(error)
                          ? 'Hors ligne : la prévision se calcule sur le serveur.'
                          : 'Lecture de la prévision impossible.',
                    ),
                    subtitle: const Text('Tirez vers le bas pour réessayer.'),
                  ),
                ),
              ],
              _ => [
                const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _contenu(BuildContext context, Reapprovisionnement r) {
    final theme = Theme.of(context);
    final lignes = _tout ? r.produits : r.aCommander;
    return [
      Card(
        key: const ValueKey('commandes-resume'),
        margin: const EdgeInsets.all(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.nombreACommander == 0
                    ? 'Rien à commander pour ${r.couvertureJours} jours.'
                    : '${r.nombreACommander} produit${r.nombreACommander > 1 ? 's' : ''} '
                          'à commander',
                style: theme.textTheme.titleMedium,
              ),
              if (r.ruptures > 0)
                Text(
                  '${r.ruptures} en rupture',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              if (r.coutEstime > 0)
                Text('Coût estimé : ${formaterFcfa(r.coutEstime)}'),
              const SizedBox(height: 8),
              Text(r.avertissement, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
      SwitchListTile(
        key: const ValueKey('commandes-tout'),
        title: const Text('Voir aussi les produits suffisants'),
        value: _tout,
        onChanged: (v) => setState(() => _tout = v),
      ),
      for (final p in lignes) _TuileCommande(p: p),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Comment c\'est calculé : ${r.methode}',
          style: theme.textTheme.bodySmall,
        ),
      ),
    ];
  }
}

class _TuileCommande extends StatelessWidget {
  const _TuileCommande({required this.p});

  final ProduitACommander p;

  static const _libelles = {
    'rupture': 'Rupture',
    'urgent': 'Urgent',
    'a_prevoir': 'À prévoir',
    'suffisant': 'Suffisant',
  };

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final (fond, texte) = switch (p.statut) {
      'rupture' ||
      'urgent' => (couleurs.errorContainer, couleurs.onErrorContainer),
      'a_prevoir' => (couleurs.tertiaryContainer, couleurs.onTertiaryContainer),
      _ => (couleurs.surfaceContainerHighest, couleurs.onSurfaceVariant),
    };
    final unite = p.unite.isEmpty ? '' : ' ${p.unite}';
    final reste = p.joursRestants == null
        ? 'pas de vente récente'
        : p.joursRestants == 0
        ? 'épuisé'
        : 'environ ${p.joursRestants} j de stock';
    return ListTile(
      key: ValueKey('commande-${p.produitId}'),
      title: Text(p.nom),
      subtitle: Text(
        [
          'Stock ${formaterQuantite(p.quantite)}$unite · $reste',
          'Vend ~${formaterQuantite(p.demandeJour)}$unite/jour',
          'Livraison ${p.delaiJours} j${p.fournisseur == null ? '' : ' (${p.fournisseur})'}',
          if (p.confianceFaible) 'Peu de ventes : estimation fragile',
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: fond,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _libelles[p.statut] ?? p.statut,
              style: TextStyle(color: texte, fontSize: 12),
            ),
          ),
          if (p.aCommander > 0)
            Text(
              '+ ${formaterQuantite(p.aCommander)}$unite',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
        ],
      ),
    );
  }
}
