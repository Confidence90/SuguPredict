import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../domain/rapports.dart';
import '../../state/rapports.dart';

/// SP-101 — Assistant du premier lancement : boutique, premier employé, 5 produits, vente
/// test. Disparaît une fois tout fait, ou quand le gérant le masque.
class CartePremiersPas extends ConsumerWidget {
  const CartePremiersPas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pas = ref.watch(premiersPasProvider).value;
    final masques = ref.watch(premiersPasMasquesProvider).value ?? true;
    if (pas == null || masques || pas.termine) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final etapes = [
      (true, 'Créer la boutique', null),
      (pas.employeAjoute, 'Ajouter un premier employé', Routes.ajoutEmploye),
      (
        pas.produitsAjoutes,
        'Ajouter ${PremiersPas.produitsAttendus} produits '
            '(${pas.produits.clamp(0, PremiersPas.produitsAttendus)}/${PremiersPas.produitsAttendus})',
        Routes.nouveauProduit,
      ),
      (pas.venteFaite, 'Faire une vente test', Routes.caisse),
    ];
    return Card(
      key: const ValueKey('premiers-pas'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: Text('Premiers pas', style: theme.textTheme.titleMedium),
              subtitle: Text('${pas.faits} étape(s) sur 4'),
              trailing: TextButton(
                key: const ValueKey('masquer-premiers-pas'),
                onPressed: () =>
                    ref.read(premiersPasMasquesProvider.notifier).masquer(),
                child: const Text('Masquer'),
              ),
            ),
            LinearProgressIndicator(value: pas.faits / 4),
            for (final (fait, titre, route) in etapes)
              ListTile(
                dense: true,
                leading: Icon(
                  fait ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: fait ? theme.colorScheme.primary : null,
                  semanticLabel: fait ? 'fait' : 'à faire',
                ),
                title: Text(
                  titre,
                  style: fait
                      ? const TextStyle(decoration: TextDecoration.lineThrough)
                      : null,
                ),
                trailing: fait || route == null
                    ? null
                    : const Icon(Icons.chevron_right),
                onTap: fait || route == null ? null : () => context.push(route),
              ),
          ],
        ),
      ),
    );
  }
}
