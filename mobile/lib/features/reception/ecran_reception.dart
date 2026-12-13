import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../data/operations/service_operations.dart';
import '../../domain/etat_session.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/session.dart';
import '../../state/tiers.dart';
import '../caisse/quantite.dart';
import '../catalogue/dialogues.dart';

class _Ligne {
  const _Ligne(this.produit, this.quantite, this.prix);

  final Produit produit;
  final int quantite;
  final int prix;

  int get total => totalLigne(quantite, prix);
}

/// M13 — Réception de marchandises (SP-40) : fournisseur, produits, quantités et prix d'achat.
/// Le stock du téléphone monte tout de suite ; le prix d'achat moyen est recalculé au serveur.
class EcranReception extends ConsumerStatefulWidget {
  const EcranReception({super.key});

  @override
  ConsumerState<EcranReception> createState() => _EcranReceptionState();
}

class _EcranReceptionState extends ConsumerState<EcranReception> {
  String? _fournisseurId;
  final _lignes = <_Ligne>[];
  bool _enCours = false;

  Future<void> _ajouterLigne() async {
    final produit = await showModalBottomSheet<Produit>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const FractionallySizedBox(
        heightFactor: 0.85,
        child: _ChoixProduit(),
      ),
    );
    if (produit == null || !mounted) return;
    final base = ref.read(baseLocaleProvider);
    final unite = await base.unite(produit.uniteId);
    if (unite == null || !mounted) return;
    final q = await demanderQuantite(context, produit.nom, unite);
    if (q == null || !mounted) return;
    final prixTexte = await demanderTexte(
      context,
      titre: produit.nom,
      libelle: "Prix d'achat unitaire (FCFA)",
      initial: produit.prixAchatMoyen > 0 ? '${produit.prixAchatMoyen}' : '',
      clavier: TextInputType.number,
      valider: (v) =>
          int.tryParse(v) == null || int.parse(v) < 0 ? 'Prix invalide.' : null,
    );
    if (prixTexte == null) return;
    setState(() {
      _lignes.removeWhere((l) => l.produit.id == produit.id);
      _lignes.add(_Ligne(produit, q, int.parse(prixTexte)));
    });
  }

  Future<void> _nouveauFournisseur(MembreConnecte session) async {
    final nom = await demanderTexte(
      context,
      titre: 'Nouveau fournisseur',
      libelle: 'Nom',
      valider: (v) => v.trim().isEmpty ? 'Nom obligatoire.' : null,
    );
    if (nom == null) return;
    final f = await ref
        .read(serviceOperationsProvider)
        .creerFournisseur(session.membre, nom: nom);
    ref.read(synchroProvider.notifier).apresOperation();
    if (mounted) setState(() => _fournisseurId = f.id);
  }

  Future<void> _valider(MembreConnecte session) async {
    if (_lignes.isEmpty) {
      afficherErreurTexte(context, 'Ajoutez au moins un produit.');
      return;
    }
    setState(() => _enCours = true);
    try {
      await ref
          .read(serviceOperationsProvider)
          .enregistrerReception(
            session.membre,
            fournisseurId: _fournisseurId,
            lignes: [
              for (final l in _lignes)
                LigneSaisieReception(
                  produitId: l.produit.id,
                  quantite: l.quantite,
                  prixAchatUnitaire: l.prix,
                ),
            ],
          );
      ref.read(synchroProvider.notifier).apresOperation();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Réception enregistrée, stock mis à jour.'),
        ),
      );
      context.pop();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final fournisseurs = ref.watch(fournisseursProvider).value ?? const [];
    final total = _lignes.fold(0, (s, l) => s + l.total);
    // Le fournisseur tout juste créé peut ne pas être encore dans la liste lue.
    final choisi = fournisseurs.any((f) => f.id == _fournisseurId)
        ? _fournisseurId
        : null;
    if (session is! MembreConnecte) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('Réception')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  // La clé suit la sélection : un fournisseur créé ici s'affiche aussitôt.
                  key: ValueKey('choix-fournisseur-$choisi'),
                  initialValue: choisi,
                  decoration: const InputDecoration(
                    labelText: 'Fournisseur',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Non précisé'),
                    ),
                    for (final f in fournisseurs)
                      DropdownMenuItem(value: f.id, child: Text(f.nom)),
                  ],
                  onChanged: (v) => setState(() => _fournisseurId = v),
                ),
              ),
              IconButton(
                key: const ValueKey('nouveau-fournisseur'),
                tooltip: 'Nouveau fournisseur',
                icon: const Icon(Icons.add_business),
                onPressed: () => _nouveauFournisseur(session),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final l in _lignes)
            ListTile(
              key: ValueKey('ligne-reception-${l.produit.id}'),
              title: Text(l.produit.nom),
              subtitle: Text(
                '${formaterQuantite(l.quantite)} × ${formaterFcfa(l.prix)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formaterFcfa(l.total)),
                  IconButton(
                    tooltip: 'Retirer',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() => _lignes.remove(l)),
                  ),
                ],
              ),
            ),
          OutlinedButton.icon(
            key: const ValueKey('ajouter-ligne-reception'),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un produit'),
            onPressed: _ajouterLigne,
          ),
          const SizedBox(height: 16),
          Text(
            'Total des achats : ${formaterFcfa(total)}',
            key: const ValueKey('total-reception'),
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: BoutonPrincipal(
            key: const ValueKey('valider-reception'),
            libelle: 'Enregistrer la réception',
            enCours: _enCours,
            onPressed: () => _valider(session),
          ),
        ),
      ),
    );
  }
}

class _ChoixProduit extends ConsumerStatefulWidget {
  const _ChoixProduit();

  @override
  ConsumerState<_ChoixProduit> createState() => _ChoixProduitState();
}

class _ChoixProduitState extends ConsumerState<_ChoixProduit> {
  String _recherche = '';

  @override
  Widget build(BuildContext context) {
    final produits =
        ref.watch(rechercheProduitsProvider(_recherche)).value ?? const [];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            key: const ValueKey('recherche-produit-reception'),
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Rechercher un produit',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _recherche = v),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final p in produits)
                ListTile(
                  key: ValueKey('choix-${p.id}'),
                  title: Text(p.nom),
                  subtitle: Text('En stock : ${formaterQuantite(p.stock)}'),
                  onTap: () => Navigator.pop(context, p),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
