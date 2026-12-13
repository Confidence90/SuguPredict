import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/erreurs.dart';
import '../../core/widgets.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/fournisseurs.dart';
import 'dialogues.dart';

/// M17 — Catégories et unités du catalogue (SP-20). Les unités courantes existent déjà ;
/// le gérant peut en ajouter (ex. « botte », « tas »).
class EcranReferentiels extends ConsumerWidget {
  const EcranReferentiels({super.key});

  Future<void> _executer(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      await ref.read(serviceSynchroProvider).tirer();
    } on ErreurApi catch (e) {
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
      () => ref
          .read(apiProvider)
          .creerCategorie(id: const Uuid().v4(), nom: nom.trim()),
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
      () => ref
          .read(apiProvider)
          .creerUnite(
            id: const Uuid().v4(),
            code: codeUnite(libelle),
            libelle: libelle.trim(),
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
