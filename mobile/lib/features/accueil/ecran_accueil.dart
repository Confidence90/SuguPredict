import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../domain/etat_session.dart';
import '../../state/session.dart';
import 'modules.dart';

/// Accueil : seules les entrées autorisées pour le rôle apparaissent (SP-13).
class EcranAccueil extends ConsumerWidget {
  const EcranAccueil({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session is! MembreConnecte) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final visibles = modules.where((m) => session.peut(m.permission)).toList();
    final finEssai = session.boutique.finEssai;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.boutique.nom),
            Text(
              '${session.utilisateur.nomComplet} · ${session.membre.role.libelle}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (choix) {
              if (choix == 'deconnexion') {
                ref.read(sessionProvider.notifier).deconnexion();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'deconnexion',
                child: Text('Se déconnecter'),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (session.horsLigne)
            const _Information(
              icone: Icons.cloud_off,
              texte: 'Hors ligne : vos informations seront mises à jour au retour du réseau.',
            ),
          if (session.boutique.statut == 'essai' && finEssai != null)
            _Information(
              icone: Icons.event,
              texte: "Période d'essai jusqu'au ${formaterDate(finEssai)}.",
            ),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // Hauteur fixe : les titres sur deux lignes tiennent sur l'Infinix Note 11.
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 148,
            ),
            children: [for (final m in visibles) _Tuile(module: m)],
          ),
        ],
      ),
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile({required this.module});

  final Module module;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disponible = module.route != null;
    return Card(
      key: ValueKey('module-${module.cle}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            context.push(module.route ?? '${Routes.bientot}/${module.cle}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(module.icone, size: 36, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text(
                module.titre,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (!disponible)
                Text(
                  'Sprint ${module.sprint}',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Information extends StatelessWidget {
  const _Information({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(leading: Icon(icone), title: Text(texte)),
    );
  }
}
