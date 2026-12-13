import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/erreurs.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../state/session.dart';

/// Choix de la boutique de travail quand la personne en a plusieurs.
class EcranChoixBoutique extends ConsumerStatefulWidget {
  const EcranChoixBoutique({super.key});

  @override
  ConsumerState<EcranChoixBoutique> createState() => _EcranChoixBoutiqueState();
}

class _EcranChoixBoutiqueState extends ConsumerState<EcranChoixBoutique> {
  String? _enCours;

  Future<void> _choisir(String boutiqueId) async {
    setState(() => _enCours = boutiqueId);
    try {
      await ref.read(sessionProvider.notifier).choisirBoutique(boutiqueId);
    } on ErreurApi catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final boutiques = session is UtilisateurConnecte
        ? session.boutiques
        : const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choisir une boutique'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(sessionProvider.notifier).deconnexion(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final b in boutiques)
            ListTile(
              leading: const Icon(Icons.storefront),
              title: Text(b.boutiqueNom),
              subtitle: Text(b.role.libelle),
              trailing: _enCours == b.boutiqueId
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: _enCours == null ? () => _choisir(b.boutiqueId) : null,
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.add_business),
            title: const Text('Créer une nouvelle boutique'),
            onTap: () => context.push(Routes.creationBoutique),
          ),
        ],
      ),
    );
  }
}
