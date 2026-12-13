import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/widgets.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import 'widgets_catalogue.dart';

/// M15 — Catalogue du gérant : recherche, ajout et modification des produits (SP-21, SP-22).
class EcranCatalogue extends ConsumerStatefulWidget {
  const EcranCatalogue({super.key});

  @override
  ConsumerState<EcranCatalogue> createState() => _EcranCatalogueState();
}

class _EcranCatalogueState extends ConsumerState<EcranCatalogue> {
  final _recherche = TextEditingController();
  String _texte = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  Future<void> _rafraichir() async {
    try {
      await ref.read(synchroProvider.notifier).lancer();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final produits = ref.watch(rechercheProduitsProvider(_texte));
    final unites = ref.watch(unitesParIdProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catalogue'),
        actions: [
          IconButton(
            tooltip: 'Catégories et unités',
            icon: const Icon(Icons.category),
            onPressed: () => context.push(Routes.referentiels),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('ajouter-produit'),
        onPressed: () => context.push(Routes.nouveauProduit),
        icon: const Icon(Icons.add),
        label: const Text('Produit'),
      ),
      body: Column(
        children: [
          ChampRecherche(
            controleur: _recherche,
            onChanged: (v) => setState(() => _texte = v),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _rafraichir,
              child: produits.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Erreur : $e')),
                data: (liste) => liste.isEmpty
                    ? ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              _texte.isEmpty
                                  ? 'Aucun produit pour le moment.\nAjoutez votre premier produit.'
                                  : 'Aucun produit ne correspond.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: liste.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) => TuileProduit(
                          produit: liste[i],
                          unite: unites[liste[i].uniteId],
                          onTap: () =>
                              context.push('${Routes.produits}/${liste[i].id}'),
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
