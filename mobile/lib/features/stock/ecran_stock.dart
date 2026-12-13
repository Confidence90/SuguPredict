import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../domain/stock.dart';
import '../../state/catalogue.dart';
import '../../state/gestion.dart';

/// M12 — Stock : produits sous le seuil en premier (liste à commander), valeur au prix
/// d'achat moyen, totale et par catégorie (SP-44, SP-45). Calculé sur le téléphone.
class EcranStock extends ConsumerWidget {
  const EcranStock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final etat = ref.watch(etatStockProvider);
    final unites = ref.watch(unitesParIdProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Stock')),
      body: switch (etat) {
        AsyncData(:final value) => ListView(
          children: [
            Card(
              margin: const EdgeInsets.all(12),
              child: ExpansionTile(
                key: const ValueKey('valeur-stock'),
                title: Text(
                  'Valeur du stock : ${formaterFcfa(value.valeurTotale)}',
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: const Text("Au prix d'achat moyen"),
                children: [
                  for (final c in value.categories)
                    ListTile(
                      dense: true,
                      title: Text(c.nom),
                      trailing: Text(formaterFcfa(c.valeur)),
                    ),
                ],
              ),
            ),
            if (value.nombreSousSeuil > 0)
              ListTile(
                key: const ValueKey('alerte-seuil'),
                leading: Icon(
                  Icons.warning_amber,
                  color: theme.colorScheme.error,
                ),
                title: Text('${value.nombreSousSeuil} produit(s) à commander'),
              ),
            for (final p in value.produits)
              ListTile(
                key: ValueKey('stock-${p.id}'),
                title: Text(p.nom),
                subtitle: Text(
                  [
                    '${formaterQuantite(p.stock)} ${unites[p.uniteId]?.libelle.toLowerCase() ?? ''}'
                        .trim(),
                    if (sousSeuil(p))
                      'à commander : ${formaterQuantite(aCommander(p))}',
                  ].join(' · '),
                ),
                leading: sousSeuil(p)
                    ? Icon(Icons.warning_amber, color: theme.colorScheme.error)
                    : const Icon(Icons.inventory_2_outlined),
                trailing: Text(
                  formaterFcfa(valeurStock(p.stock, p.prixAchatMoyen)),
                ),
                onTap: () => context.push('${Routes.stock}/${p.id}'),
              ),
          ],
        ),
        AsyncError() => const Center(
          child: Text('Lecture du stock impossible.'),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}
