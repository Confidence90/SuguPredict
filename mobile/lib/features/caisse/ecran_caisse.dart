import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/panier.dart';
import '../catalogue/widgets_catalogue.dart';
import '../scan/scanner.dart';
import 'quantite.dart';

/// M06 — Caisse : recherche locale dès 2 lettres, hors ligne (SP-24), ajout au panier (SP-30).
class EcranCaisse extends ConsumerStatefulWidget {
  const EcranCaisse({super.key});

  static const lettresMinimum = 2;

  @override
  ConsumerState<EcranCaisse> createState() => _EcranCaisseState();
}

class _EcranCaisseState extends ConsumerState<EcranCaisse> {
  final _recherche = TextEditingController();
  String _texte = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  /// Moins de 2 lettres : on affiche le début du catalogue plutôt qu'une liste vide.
  String get _requete =>
      _texte.trim().length >= EcranCaisse.lettresMinimum ? _texte : '';

  Future<void> _ajouter(Produit produit, Unite? unite) async {
    final decimale = unite?.decimale ?? false;
    var quantite = millieme;
    if (decimale) {
      final saisie = await demanderQuantite(context, produit.nom, unite!);
      if (saisie == null) return;
      quantite = saisie;
    }
    ref
        .read(panierProvider.notifier)
        .ajouter(produit, decimale: decimale, quantite: quantite);
    _recherche.clear();
    setState(() => _texte = '');
  }

  /// SP-25 — Le produit scanné va droit au panier ; un code inconnu est signalé.
  Future<void> _scanner() async {
    final code = await ref.read(lecteurCodeBarresProvider)(context);
    if (code == null || !mounted) return;
    final produit = await ref
        .read(baseLocaleProvider)
        .produitParCodeBarres(code);
    if (!mounted) return;
    if (produit == null) {
      afficherErreurTexte(
        context,
        'Aucun produit avec le code $code. Le gérant peut le saisir dans la fiche produit.',
      );
      return;
    }
    await _ajouter(produit, ref.read(unitesParIdProvider)[produit.uniteId]);
  }

  Future<void> _envoyer() async {
    try {
      await ref.read(synchroProvider.notifier).lancer();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final produits = ref.watch(rechercheProduitsProvider(_requete));
    final unites = ref.watch(unitesParIdProvider);
    final panier = ref.watch(panierProvider);
    final enAttente = ref.watch(nombreEnAttenteProvider).value ?? 0;
    final synchro = ref.watch(synchroProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Caisse'),
        actions: [
          IconButton(
            key: const ValueKey('scanner-caisse'),
            tooltip: 'Scanner un code-barres',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scanner,
          ),
        ],
      ),
      body: Column(
        children: [
          if (enAttente > 0)
            MaterialBanner(
              key: const ValueKey('bandeau-attente'),
              leading: const Icon(Icons.cloud_upload_outlined),
              content: Text(
                enAttente == 1
                    ? "1 vente enregistrée sur le téléphone, en attente d'envoi."
                    : "$enAttente ventes enregistrées sur le téléphone, en attente d'envoi.",
              ),
              actions: [
                TextButton(
                  onPressed: synchro.enCours ? null : _envoyer,
                  child: Text(synchro.enCours ? 'Envoi…' : 'Envoyer'),
                ),
              ],
            ),
          ChampRecherche(
            controleur: _recherche,
            autofocus: true,
            indication: 'Rechercher un produit (2 lettres)',
            onChanged: (v) => setState(() => _texte = v),
          ),
          Expanded(
            child: produits.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Erreur : $e')),
              data: (liste) => liste.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _requete.isEmpty
                              ? 'Le catalogue est vide. Le gérant ajoute les produits dans « Catalogue ».'
                              : 'Aucun produit ne correspond.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: liste.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => TuileProduit(
                        produit: liste[i],
                        unite: unites[liste[i].uniteId],
                        onTap: () =>
                            _ajouter(liste[i], unites[liste[i].uniteId]),
                      ),
                    ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: panier.estVide
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  key: const ValueKey('voir-panier'),
                  onPressed: () => context.push(Routes.panier),
                  icon: const Icon(Icons.shopping_basket),
                  label: Text(
                    'Panier · ${panier.nombreArticles} '
                    '${panier.nombreArticles > 1 ? 'articles' : 'article'} · ${formaterFcfa(panier.total)}',
                  ),
                ),
              ),
            ),
    );
  }
}
