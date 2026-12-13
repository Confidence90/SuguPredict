import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../domain/permissions.dart';
import '../../domain/ventes.dart';
import '../../state/donnees.dart';
import '../../state/session.dart';
import '../../state/tiers.dart';
import '../recu/boutons_partage.dart';

/// Détail d'une vente, reçu à partager et annulation par le gérant (SP-35).
class EcranDetailVente extends ConsumerWidget {
  const EcranDetailVente({super.key, required this.vente});

  final VenteHistorique vente;

  Future<void> _annuler(BuildContext context, WidgetRef ref) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final motif = await demanderMotif(context);
    if (motif == null) return;
    try {
      await ref
          .read(serviceOperationsProvider)
          .annulerVente(
            session.membre,
            venteId: vente.id,
            motif: motif,
            lignes: [
              for (final l in vente.lignes)
                if (l.produitId != null)
                  (produitId: l.produitId!, quantite: l.quantite),
            ],
            clientId: vente.clientId,
            montantCredit: vente.montantCredit,
          );
      ref.read(synchroProvider.notifier).apresOperation();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Vente annulée : le stock et la dette du client sont rétablis.',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final annulationEnAttente =
        ref.watch(annulationsEnAttenteProvider).value?.contains(vente.id) ??
        false;
    final boutique = session is MembreConnecte ? session.boutique.nom : '';
    final peutAnnuler =
        session is MembreConnecte &&
        session.peut(Droit.ventesAnnuler) &&
        !vente.annulee &&
        !annulationEnAttente;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text('Reçu ${vente.numero}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(formaterDateHeure(vente.date), textAlign: TextAlign.center),
          if (vente.caissier != null)
            Text('Servi par ${vente.caissier}', textAlign: TextAlign.center),
          if (vente.annulee)
            Card(
              key: const ValueKey('vente-annulee'),
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.block),
                title: const Text('Vente annulée'),
                subtitle: vente.motifAnnulation == null
                    ? null
                    : Text(vente.motifAnnulation!),
              ),
            ),
          if (annulationEnAttente)
            const Card(
              key: ValueKey('annulation-en-attente'),
              child: ListTile(
                leading: Icon(Icons.cloud_upload_outlined),
                title: Text("Annulation en attente d'envoi"),
              ),
            ),
          const Divider(),
          for (final l in vente.lignes)
            ListTile(
              dense: true,
              title: Text(l.libelle),
              subtitle: Text(
                '${formaterQuantite(l.quantite)} × ${formaterFcfa(l.prixUnitaire)}',
              ),
              trailing: Text(formaterFcfa(l.total)),
            ),
          const Divider(),
          if (vente.remise > 0) ...[
            _Ligne('Sous-total', formaterFcfa(vente.totalBrut)),
            _Ligne('Remise', '-${formaterFcfa(vente.remise)}'),
          ],
          _Ligne('Total', formaterFcfa(vente.totalNet), gras: true),
          if (vente.paye > 0)
            _Ligne(
              'Payé (${vente.modes.join(', ')})',
              formaterFcfa(vente.paye),
            ),
          if (vente.montantCredit > 0)
            _Ligne(
              'À crédit${vente.clientNom == null ? '' : ' (${vente.clientNom})'}',
              formaterFcfa(vente.montantCredit),
            ),
          const SizedBox(height: 24),
          BoutonsPartageRecu(recu: vente.recu(boutique)),
          if (peutAnnuler) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('annuler-vente'),
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              icon: const Icon(Icons.block),
              label: const Text('Annuler la vente'),
              onPressed: () => _annuler(context, ref),
            ),
          ],
        ],
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.gauche, this.droite, {this.gras = false});

  final String gauche;
  final String droite;
  final bool gras;

  @override
  Widget build(BuildContext context) {
    final style = gras ? Theme.of(context).textTheme.titleMedium : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(gauche, style: style)),
          Text(droite, style: style),
        ],
      ),
    );
  }
}

/// Motif d'annulation, obligatoire (3 caractères au moins), comme côté serveur.
Future<String?> demanderMotif(BuildContext context) {
  final champ = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Annuler la vente'),
        content: TextField(
          key: const ValueKey('motif-annulation'),
          controller: champ,
          autofocus: true,
          maxLength: 255,
          decoration: const InputDecoration(
            labelText: 'Motif (obligatoire)',
            hintText: 'Ex. erreur de saisie, article rendu',
          ),
          onChanged: (_) => setState(() {}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Retour'),
          ),
          FilledButton(
            key: const ValueKey('confirmer-annulation'),
            onPressed: champ.text.trim().length < 3
                ? null
                : () => Navigator.pop(context, champ.text.trim()),
            child: const Text("Confirmer l'annulation"),
          ),
        ],
      ),
    ),
  );
}
