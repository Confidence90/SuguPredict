import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/erreurs.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../domain/modeles.dart';
import '../../state/fournisseurs.dart';
import '../../state/session.dart';

final employesProvider = FutureProvider.autoDispose<List<Employe>>(
  (ref) => ref.watch(apiProvider).employes(),
);

/// M20 — Employés : liste, ajout, désactivation (SP-12, SP-15). Réservé au gérant.
class EcranEmployes extends ConsumerWidget {
  const EcranEmployes({super.key});

  Future<void> _basculer(
    BuildContext context,
    WidgetRef ref,
    Employe e,
    bool actif,
  ) async {
    try {
      await ref.read(apiProvider).modifierEmploye(e.id, actif: actif);
      ref.invalidate(employesProvider);
    } on ErreurApi catch (erreur) {
      if (context.mounted) afficherErreur(context, erreur);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final employes = ref.watch(employesProvider);
    final session = ref.watch(sessionProvider);
    final moi = session is MembreConnecte ? session.membre.id : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Employés')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final ajoute = await context.push<bool>(Routes.ajoutEmploye);
          if (ajoute == true) ref.invalidate(employesProvider);
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Ajouter'),
      ),
      body: employes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erreur, _) => _Erreur(
          message: erreur is ErreurApi
              ? erreur.message
              : 'Impossible de charger les employés.',
          onReessayer: () => ref.invalidate(employesProvider),
        ),
        data: (liste) => RefreshIndicator(
          onRefresh: () => ref.refresh(employesProvider.future),
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: liste.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final e = liste[i];
              return SwitchListTile(
                key: ValueKey('employe-${e.id}'),
                value: e.actif,
                onChanged: e.id == moi
                    ? null
                    : (v) => _basculer(context, ref, e, v),
                title: Text(e.nomComplet + (e.id == moi ? ' (vous)' : '')),
                subtitle: Text(
                  '${e.role.libelle} · ${e.telephone} · reçus ${e.prefixeRecu}',
                ),
                secondary: CircleAvatar(child: Text(e.prefixeRecu)),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Erreur extends StatelessWidget {
  const _Erreur({required this.message, required this.onReessayer});

  final String message;
  final VoidCallback onReessayer;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: onReessayer,
            child: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}
