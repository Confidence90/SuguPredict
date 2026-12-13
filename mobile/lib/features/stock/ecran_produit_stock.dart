import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/etat_session.dart';
import '../../domain/permissions.dart';
import '../../domain/stock.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/gestion.dart';
import '../../state/session.dart';

/// Fiche stock d'un produit : quantité, seuil, valeur, ajustement (SP-41) et historique des
/// mouvements (SP-43, lu sur le serveur).
class EcranProduitStock extends ConsumerWidget {
  const EcranProduitStock({super.key, required this.produitId});

  final String produitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final produit = ref.watch(produitSurveilleProvider(produitId)).value;
    final session = ref.watch(sessionProvider);
    final unite = produit == null
        ? null
        : ref.watch(unitesParIdProvider)[produit.uniteId];
    if (produit == null || session is! MembreConnecte) {
      return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
    }
    final peutAjuster = session.peut(Droit.stockAjuster);
    final voitHistorique = peutAjuster || session.peut(Droit.rapportsConsulter);
    return Scaffold(
      appBar: AppBar(title: Text(produit.nom)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(
            title: const Text('En stock'),
            trailing: Text(
              '${formaterQuantite(produit.stock)} ${unite?.libelle.toLowerCase() ?? ''}',
              key: const ValueKey('quantite-stock'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            title: const Text('Seuil minimum'),
            trailing: Text(formaterQuantite(produit.seuilMinimum)),
          ),
          ListTile(
            title: const Text('Valeur'),
            trailing: Text(
              formaterFcfa(valeurStock(produit.stock, produit.prixAchatMoyen)),
            ),
          ),
          if (peutAjuster)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: OutlinedButton.icon(
                key: const ValueKey('ajuster-stock'),
                icon: const Icon(Icons.tune),
                label: const Text('Ajuster le stock'),
                onPressed: () => ajusterStock(context, ref, produit, unite),
              ),
            ),
          if (voitHistorique) ...[
            const Divider(),
            Text('Historique', style: Theme.of(context).textTheme.titleMedium),
            _Historique(produitId: produitId),
          ],
        ],
      ),
    );
  }
}

class _Historique extends ConsumerWidget {
  const _Historique({required this.produitId});

  final String produitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(mouvementsProvider(produitId))) {
      AsyncData(:final value) => Column(
        children: [
          for (final m in value)
            ListTile(
              dense: true,
              title: Text(
                [m.libelle, if (m.motif.isNotEmpty) '(${m.motif})'].join(' '),
              ),
              subtitle: Text(
                [
                  DateFormat('dd/MM/yyyy HH:mm').format(m.date.toUtc()),
                  ?m.auteur,
                  if (m.note.isNotEmpty) m.note,
                ].join(' · '),
              ),
              trailing: Text(
                '${m.quantite > 0 ? '+' : ''}${formaterQuantite(m.quantite)}',
              ),
            ),
        ],
      ),
      AsyncError(:final error) => Padding(
        key: const ValueKey('historique-indisponible'),
        padding: const EdgeInsets.all(16),
        child: Text(
          estErreurReseau(error)
              ? "L'historique se lit en ligne : reconnectez-vous pour le voir."
              : 'Historique indisponible.',
        ),
      ),
      _ => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

/// SP-41 — Perte ou ajout, quantité, motif ; le stock du téléphone change tout de suite.
Future<void> ajusterStock(
  BuildContext context,
  WidgetRef ref,
  Produit produit,
  Unite? unite,
) async {
  final quantite = TextEditingController();
  final note = TextEditingController();
  var perte = true;
  var motif = MotifAjustement.casse;
  String? erreur;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Ajuster : ${produit.nom}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Perte')),
                  ButtonSegment(value: false, label: Text('Ajout')),
                ],
                selected: {perte},
                onSelectionChanged: (s) => setState(() => perte = s.first),
              ),
              TextField(
                key: const ValueKey('ajustement-quantite'),
                controller: quantite,
                autofocus: true,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: unite?.decimale ?? false,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Quantité',
                  errorText: erreur,
                ),
              ),
              DropdownButtonFormField<MotifAjustement>(
                isExpanded: true,
                key: const ValueKey('ajustement-motif'),
                initialValue: motif,
                decoration: const InputDecoration(labelText: 'Motif'),
                items: [
                  for (final m in MotifAjustement.values)
                    DropdownMenuItem(value: m, child: Text(m.libelle)),
                ],
                onChanged: (m) => setState(() => motif = m!),
              ),
              TextField(
                key: const ValueKey('ajustement-note'),
                controller: note,
                decoration: InputDecoration(
                  labelText: motif == MotifAjustement.autre
                      ? 'Précision (obligatoire)'
                      : 'Note (facultatif)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('ajustement-valider'),
            onPressed: () {
              final q = lireQuantite(quantite.text);
              if (q == null || q <= 0) {
                setState(() => erreur = 'Quantité invalide.');
              } else if (!(unite?.decimale ?? false) && q % millieme != 0) {
                setState(() => erreur = 'Nombre entier attendu.');
              } else if (motif == MotifAjustement.autre &&
                  note.text.trim().length < 3) {
                setState(() => erreur = 'Précisez le motif « Autre ».');
              } else {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    ),
  );
  final session = ref.read(sessionProvider);
  if (ok != true || session is! MembreConnecte) return;
  final q = lireQuantite(quantite.text)!;
  try {
    await ref
        .read(serviceOperationsProvider)
        .ajusterStock(
          session.membre,
          produitId: produit.id,
          quantite: perte ? -q : q,
          motif: motif,
          note: note.text,
        );
    ref.read(synchroProvider.notifier).apresOperation();
  } catch (e) {
    if (context.mounted) afficherErreur(context, e);
  }
}
