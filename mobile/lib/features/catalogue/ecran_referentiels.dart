import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/operations/service_operations.dart';
import '../../domain/etat_session.dart';
import '../../domain/modeles.dart';
import '../../core/widgets.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/session.dart';
import 'dialogues.dart';

/// M17 — Catégories et unités du catalogue (SP-20). Les unités courantes existent déjà ;
/// le gérant peut en ajouter (ex. « botte », « tas »).
class EcranReferentiels extends ConsumerWidget {
  const EcranReferentiels({super.key});

  /// Marche hors ligne : la catégorie ou l'unité part avec la file d'opérations.
  Future<void> _executer(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(ServiceOperations ops, Membre membre) action,
  ) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    try {
      await action(ref.read(serviceOperationsProvider), session.membre);
      ref.read(synchroProvider.notifier).apresOperation();
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  Future<void> _ajouterCategorie(BuildContext context, WidgetRef ref) async {
    final nom = await demanderTexte(
      context,
      titre: 'Nouvelle catégorie',
      libelle: 'Nom',
    );
    if (nom == null || nom.trim().isEmpty || !context.mounted) return;
    await _executer(
      context,
      ref,
      (ops, membre) => ops.creerCategorie(membre, nom: nom),
    );
  }

  Future<void> _ajouterUnite(BuildContext context, WidgetRef ref) async {
    final libelle = await demanderTexte(
      context,
      titre: 'Nouvelle unité',
      libelle: 'Nom (ex. Botte)',
    );
    if (libelle == null || libelle.trim().isEmpty || !context.mounted) return;
    final decimale = await confirmer(
      context,
      titre: 'Vente au détail ?',
      message:
          'Peut-on vendre une fraction de « ${libelle.trim()} » (ex. 0,5) ?',
      action: 'Oui',
    );
    if (!context.mounted) return;
    await _executer(
      context,
      ref,
      (ops, membre) => ops.creerUnite(
        membre,
        code: codeUnite(libelle),
        libelle: libelle,
        decimale: decimale,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categoriesProvider).value ?? const [];
    final unites = ref.watch(unitesProvider).value ?? const [];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Catégories et unités')),
      body: ListView(
        children: [
          ListTile(
            title: Text('Catégories', style: theme.textTheme.titleLarge),
            trailing: TextButton.icon(
              key: const ValueKey('ajouter-categorie'),
              onPressed: () => _ajouterCategorie(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter'),
            ),
          ),
          if (categories.isEmpty)
            const ListTile(title: Text('Aucune catégorie pour le moment.')),
          for (final c in categories)
            ListTile(
              leading: const Icon(Icons.label_outline),
              title: Text(c.nom),
            ),
          const Divider(),
          ListTile(
            title: Text('Unités', style: theme.textTheme.titleLarge),
            trailing: TextButton.icon(
              onPressed: () => _ajouterUnite(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter'),
            ),
          ),
          for (final u in unites)
            ListTile(
              leading: const Icon(Icons.straighten),
              title: Text(u.libelle),
              subtitle: Text(
                u.decimale ? 'Vente au détail possible' : 'Vente à l’unité',
              ),
            ),
        ],
      ),
    );
  }
}

/// « Botte d'oignons » → « botte-d-oignons » (code attendu par le serveur).
String codeUnite(String libelle) {
  final code = normaliserCode(libelle);
  return code.length > 20 ? code.substring(0, 20) : code;
}

String normaliserCode(String texte) => texte
    .toLowerCase()
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');
