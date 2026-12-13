import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../domain/etat_session.dart';
import '../../domain/permissions.dart';
import '../../state/donnees.dart';
import '../../state/rapports.dart';
import '../../state/verrou.dart';
import '../../state/session.dart';
import '../rapports/carte_aujourdhui.dart';
import 'modules.dart';
import 'premiers_pas.dart';

/// Accueil : seules les entrées autorisées pour le rôle apparaissent (SP-13).
class EcranAccueil extends ConsumerWidget {
  const EcranAccueil({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session is! MembreConnecte) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final visibles = modules
        .where(
          (m) =>
              session.peut(m.permission) ||
              m.autresPermissions.any(session.peut),
        )
        .toList();
    final finEssai = session.boutique.finEssai;
    final verrou = ref.watch(verrouProvider);
    final synchro = ref.watch(synchroProvider);
    final enAttente = ref.watch(nombreEnAttenteProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.boutique.nom),
            Text(
              '${session.utilisateur.nomComplet} · ${session.membre.role.libelle}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (choix) {
              switch (choix) {
                case 'deconnexion':
                  ref.read(sessionProvider.notifier).deconnexion();
                case 'pin':
                  context.push(Routes.pin);
                case 'verrouiller':
                  ref.read(verrouProvider.notifier).verrouiller();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'pin', child: Text('Code PIN')),
              if (verrou.pinDefini)
                const PopupMenuItem(
                  value: 'verrouiller',
                  child: Text('Verrouiller maintenant'),
                ),
              const PopupMenuItem(
                value: 'deconnexion',
                child: Text('Se déconnecter'),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () {
          ref.invalidate(tableauDeBordProvider);
          return ref.read(synchroProvider.notifier).lancer().catchError((_) {});
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _EtatSynchro(etat: synchro, enAttente: enAttente),
            if (!verrou.pinDefini && session.peut(Droit.ventesEnregistrer))
              Card(
                key: const ValueKey('bandeau-pin'),
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.pin),
                  title: const Text('Protégez la caisse avec un code PIN'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(Routes.pin),
                ),
              ),
            if (session.peut(Droit.membresGerer)) const CartePremiersPas(),
            if (session.peut(Droit.rapportsConsulter)) const CarteAujourdhui(),
            if (session.horsLigne)
              const _Information(
                icone: Icons.cloud_off,
                texte: 'Hors ligne : vos informations seront mises à jour au retour du réseau.',
              ),
            if (session.boutique.statut == 'essai' && finEssai != null)
              _Information(
                icone: Icons.event,
                texte: "Période d'essai jusqu'au ${formaterDate(finEssai)}.",
              ),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              // Hauteur fixe : les titres sur deux lignes tiennent sur l'Infinix Note 11.
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 148,
              ),
              children: [for (final m in visibles) _Tuile(module: m)],
            ),
          ],
        ),
      ),
    );
  }
}

/// « À jour · 10:41 » si rien n'attend ; sinon « Dernière synchro 10:41 », avec la date
/// quand ce n'était pas aujourd'hui.
String libelleDerniereSynchro(
  DateTime derniere, {
  required bool aJour,
  DateTime? maintenant,
}) {
  final m = maintenant ?? DateTime.now();
  final memeJour =
      derniere.year == m.year &&
      derniere.month == m.month &&
      derniere.day == m.day;
  final heure = memeJour
      ? DateFormat.Hm().format(derniere)
      : DateFormat('dd/MM HH:mm').format(derniere);
  return aJour ? 'À jour · $heure' : 'Dernière synchro $heure';
}

/// Indicateur de synchronisation (SP-64) : hors ligne, opérations en attente, opérations
/// refusées, heure de la dernière synchronisation réussie.
class _EtatSynchro extends StatelessWidget {
  const _EtatSynchro({required this.etat, required this.enAttente});

  final EtatSynchro etat;
  final int enAttente;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final derniere = etat.derniere;
    final texte = etat.enCours
        ? 'Synchronisation…'
        : [
            if (etat.horsLigne) 'Hors ligne',
            if (enAttente > 0) '$enAttente en attente',
            if (etat.rejetees > 0) '${etat.rejetees} refusée(s) par le serveur',
            if (derniere != null)
              libelleDerniereSynchro(
                derniere,
                aJour: !etat.horsLigne && enAttente == 0,
              ),
          ].join(' · ');
    if (texte.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            etat.horsLigne ? Icons.cloud_off : Icons.cloud_done_outlined,
            size: 16,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              texte,
              key: const ValueKey('etat-synchro'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile({required this.module});

  final Module module;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disponible = module.route != null;
    return Card(
      key: ValueKey('module-${module.cle}'),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            context.push(module.route ?? '${Routes.bientot}/${module.cle}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(module.icone, size: 36, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text(
                module.titre,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (!disponible)
                Text(
                  'Sprint ${module.sprint}',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Information extends StatelessWidget {
  const _Information({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(leading: Icon(icone), title: Text(texte)),
    );
  }
}
