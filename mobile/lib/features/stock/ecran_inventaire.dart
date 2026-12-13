import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../domain/etat_session.dart';
import '../../domain/permissions.dart';
import '../../domain/stock.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/gestion.dart';
import '../../state/session.dart';
import '../catalogue/dialogues.dart';

/// M15 — Inventaire guidé (SP-42) : choix des catégories, comptage produit par produit gardé
/// sur le téléphone (reprise possible), écarts estimés, envoi ; le gérant valide.
class EcranInventaire extends ConsumerWidget {
  const EcranInventaire({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brouillon = ref.watch(brouillonInventaireProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Inventaire')),
      body: switch (brouillon) {
        AsyncData(value: final b?) => _Comptage(brouillon: b),
        AsyncData() => const _Depart(),
        AsyncError() => const Center(child: Text('Lecture impossible.')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Depart extends ConsumerStatefulWidget {
  const _Depart();

  @override
  ConsumerState<_Depart> createState() => _DepartState();
}

class _DepartState extends ConsumerState<_Depart> {
  final _choix = <String>{};

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider).value ?? const <Categorie>[];
    final session = ref.watch(sessionProvider);
    final gerant =
        session is MembreConnecte && session.peut(Droit.inventairesValider);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (gerant) const _AValider(),
        Text(
          'Nouveau comptage : choisissez les rayons à compter',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final c in [
          for (final c in categories) (c.id, c.nom),
          ('null', 'Sans catégorie'),
        ])
          CheckboxListTile(
            key: ValueKey('categorie-${c.$1}'),
            title: Text(c.$2),
            value: _choix.contains(c.$1),
            onChanged: (v) =>
                setState(() => v! ? _choix.add(c.$1) : _choix.remove(c.$1)),
          ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('commencer-inventaire'),
          onPressed: _choix.isEmpty
              ? null
              : () => ref
                    .read(brouillonInventaireProvider.notifier)
                    .commencer(_choix.toList()),
          child: const Text('Commencer le comptage'),
        ),
      ],
    );
  }
}

/// Inventaires comptés sur d'autres téléphones, que le gérant peut valider (en ligne).
class _AValider extends ConsumerWidget {
  const _AValider();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liste = ref.watch(inventairesServeurProvider).value ?? const [];
    final enCours = liste.where((i) => i.enCours).toList();
    if (enCours.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Column(
        children: [
          const ListTile(title: Text('Comptages à valider')),
          for (final i in enCours)
            ListTile(
              key: ValueKey('inventaire-${i.id}'),
              leading: const Icon(Icons.fact_check_outlined),
              title: Text(
                'Du ${DateFormat('dd/MM/yyyy').format(i.commenceLe.toUtc())} · ${i.nombreLignes} produit(s)',
              ),
              subtitle: Text('Compté par ${i.creePar}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('${Routes.inventaire}/${i.id}'),
            ),
        ],
      ),
    );
  }
}

class _Comptage extends ConsumerWidget {
  const _Comptage({required this.brouillon});

  final BrouillonInventaire brouillon;

  Future<void> _compter(
    BuildContext context,
    WidgetRef ref,
    Produit p,
    Unite? unite,
  ) async {
    final initial = brouillon.comptes[p.id];
    final texte = await demanderTexte(
      context,
      titre: p.nom,
      libelle: 'Quantité comptée (${unite?.libelle.toLowerCase() ?? ''})',
      initial: initial == null ? '' : formaterQuantite(initial),
      clavier: TextInputType.numberWithOptions(
        decimal: unite?.decimale ?? false,
      ),
      valider: (v) {
        final q = lireQuantite(v);
        if (q == null || q < 0) return 'Quantité invalide.';
        if (!(unite?.decimale ?? false) && q % millieme != 0) {
          return 'Nombre entier attendu.';
        }
        return null;
      },
    );
    if (texte != null) {
      await ref
          .read(brouillonInventaireProvider.notifier)
          .compter(p.id, lireQuantite(texte));
    }
  }

  Future<void> _terminer(
    BuildContext context,
    WidgetRef ref,
    List<Produit> produits,
  ) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final gerant = session.peut(Droit.inventairesValider);
    final ecarts = ecartsLocaux(brouillon, produits);
    final total = ecarts.fold(0, (s, e) => s + e.valeur);
    final confirme = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Écarts estimés',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'Total : ${formaterFcfa(total)}',
                key: const ValueKey('total-ecarts'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in ecarts.where((e) => e.ecart != 0))
                      ListTile(
                        dense: true,
                        title: Text(e.produit.nom),
                        subtitle: Text(
                          'Compté ${formaterQuantite(e.compte)} · attendu ${formaterQuantite(e.produit.stock)}',
                        ),
                        trailing: Text(
                          '${e.ecart > 0 ? '+' : ''}${formaterQuantite(e.ecart)} · ${formaterFcfa(e.valeur)}',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                gerant
                    ? 'Valider met le stock à jour avec ces comptages.'
                    : 'Le comptage sera envoyé ; le gérant le validera.',
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const ValueKey('envoyer-inventaire'),
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  gerant ? "Valider l'inventaire" : 'Envoyer le comptage',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirme != true) return;
    try {
      await ref
          .read(serviceOperationsProvider)
          .envoyerInventaire(session.membre, brouillon, valider: gerant);
      await ref.read(brouillonInventaireProvider.notifier).abandonner();
      ref.read(synchroProvider.notifier).apresOperation();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              gerant ? 'Inventaire validé.' : 'Comptage envoyé au gérant.',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tous = ref.watch(produitsActifsProvider).value ?? const <Produit>[];
    final unites = ref.watch(unitesParIdProvider);
    final produits = tous.where(brouillon.concerne).toList();
    final comptes = produits
        .where((p) => brouillon.comptes.containsKey(p.id))
        .length;
    return Column(
      children: [
        ListTile(
          title: Text(
            '$comptes / ${produits.length} produit(s) compté(s)',
            key: const ValueKey('avancement-inventaire'),
          ),
          subtitle: const Text(
            'Le comptage est gardé sur le téléphone : reprenez quand vous voulez.',
          ),
          trailing: TextButton(
            key: const ValueKey('abandonner-inventaire'),
            onPressed: () async {
              if (await confirmer(
                context,
                titre: 'Abandonner le comptage ?',
                message: 'Les quantités déjà comptées seront perdues.',
                action: 'Abandonner',
              )) {
                await ref
                    .read(brouillonInventaireProvider.notifier)
                    .abandonner();
              }
            },
            child: const Text('Abandonner'),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: [
              for (final p in produits)
                ListTile(
                  key: ValueKey('compter-${p.id}'),
                  title: Text(p.nom),
                  leading: Icon(
                    brouillon.comptes.containsKey(p.id)
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  trailing: Text(
                    brouillon.comptes.containsKey(p.id)
                        ? formaterQuantite(brouillon.comptes[p.id]!)
                        : 'à compter',
                  ),
                  onTap: () => _compter(context, ref, p, unites[p.uniteId]),
                ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: BoutonPrincipal(
              key: const ValueKey('terminer-inventaire'),
              libelle: 'Voir les écarts et terminer',
              onPressed: comptes == 0
                  ? null
                  : () => _terminer(context, ref, produits),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comptage reçu d'un autre téléphone : écarts calculés par le serveur, validation du gérant.
class EcranInventaireServeur extends ConsumerStatefulWidget {
  const EcranInventaireServeur({super.key, required this.inventaireId});

  final String inventaireId;

  @override
  ConsumerState<EcranInventaireServeur> createState() =>
      _EcranInventaireServeurState();
}

class _EcranInventaireServeurState
    extends ConsumerState<EcranInventaireServeur> {
  bool _enCours = false;

  Future<void> _valider() async {
    setState(() => _enCours = true);
    try {
      await ref.read(apiValidationInventaireProvider)(widget.inventaireId);
      ref.invalidate(inventaireServeurProvider(widget.inventaireId));
      ref.invalidate(inventairesServeurProvider);
      ref.read(synchroProvider.notifier).apresOperation();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(inventaireServeurProvider(widget.inventaireId));
    return Scaffold(
      appBar: AppBar(title: const Text("Écarts d'inventaire")),
      body: switch (inv) {
        AsyncData(:final value) => ListView(
          children: [
            ListTile(
              title: Text(
                'Total des écarts : ${formaterFcfa(value.valeurEcarts)}',
                key: const ValueKey('total-ecarts-serveur'),
              ),
              subtitle: Text(
                value.enCours ? 'En attente de validation' : 'Validé',
              ),
            ),
            for (final l in value.lignes)
              ListTile(
                dense: true,
                title: Text(l.produitNom),
                subtitle: Text(
                  'Compté ${formaterQuantite(l.compte)} · attendu ${formaterQuantite(l.theorique)}',
                ),
                trailing: Text(
                  '${l.ecart > 0 ? '+' : ''}${formaterQuantite(l.ecart)} · ${formaterFcfa(l.valeur)}',
                ),
              ),
          ],
        ),
        AsyncError() => const Center(
          child: Text("Les écarts se lisent en ligne : reconnectez-vous."),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
      bottomNavigationBar: inv.value?.enCours ?? false
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: BoutonPrincipal(
                  key: const ValueKey('valider-inventaire-serveur'),
                  libelle: "Valider l'inventaire",
                  enCours: _enCours,
                  onPressed: _valider,
                ),
              ),
            )
          : null,
    );
  }
}
