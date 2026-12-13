import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../domain/panier.dart';
import '../../data/local/base_locale.dart';
import '../../state/donnees.dart';
import '../../state/panier.dart';
import 'quantite.dart';

/// M07 — Panier : quantités, retrait, total en FCFA (SP-30).
class EcranPanier extends ConsumerWidget {
  const EcranPanier({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final panier = ref.watch(panierProvider);
    final notifier = ref.read(panierProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panier'),
        actions: [
          if (!panier.estVide)
            TextButton(onPressed: notifier.vider, child: const Text('Vider')),
        ],
      ),
      body: panier.estVide
          ? const Center(child: Text('Le panier est vide.'))
          : ListView.separated(
              itemCount: panier.lignes.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) => _Ligne(ligne: panier.lignes[i]),
            ),
      bottomNavigationBar: panier.estVide
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text('Total', style: theme.textTheme.titleLarge),
                        const Spacer(),
                        Text(
                          formaterFcfa(panier.total),
                          key: const ValueKey('total-panier'),
                          style: theme.textTheme.headlineSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const ValueKey('encaisser'),
                      onPressed: () => context.push(Routes.encaissement),
                      child: const Text('Encaisser'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Ligne extends ConsumerWidget {
  const _Ligne({required this.ligne});

  final LignePanier ligne;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(panierProvider.notifier);
    return ListTile(
      key: ValueKey('ligne-${ligne.produitId}'),
      title: Text(ligne.nom, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${formaterQuantite(ligne.quantite)} × ${formaterFcfa(ligne.prixUnitaire)} = ${formaterFcfa(ligne.total)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ligne.decimale)
            IconButton(
              tooltip: 'Changer la quantité',
              icon: const Icon(Icons.edit),
              onPressed: () async {
                final u = await _unite(ref);
                if (u == null || !context.mounted) return;
                final q = await demanderQuantite(
                  context,
                  ligne.nom,
                  u,
                  initiale: ligne.quantite,
                );
                if (q != null) notifier.changerQuantite(ligne.produitId, q);
              },
            )
          else ...[
            IconButton(
              key: ValueKey('moins-${ligne.produitId}'),
              tooltip: 'Un de moins',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => notifier.changerQuantite(
                ligne.produitId,
                ligne.quantite - millieme,
              ),
            ),
            IconButton(
              key: ValueKey('plus-${ligne.produitId}'),
              tooltip: 'Un de plus',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () => notifier.changerQuantite(
                ligne.produitId,
                ligne.quantite + millieme,
              ),
            ),
          ],
          IconButton(
            tooltip: 'Retirer',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => notifier.retirer(ligne.produitId),
          ),
        ],
      ),
    );
  }

  Future<Unite?> _unite(WidgetRef ref) async {
    final base = ref.read(baseLocaleProvider);
    final produit = await base.produit(ligne.produitId);
    return produit == null ? null : base.unite(produit.uniteId);
  }
}
