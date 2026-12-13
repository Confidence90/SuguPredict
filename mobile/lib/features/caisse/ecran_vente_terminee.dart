import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../data/ventes/service_vente.dart';
import '../recu/boutons_partage.dart';

/// M09 — Confirmation de la vente : numéro de reçu, monnaie à rendre, état de l'envoi et
/// partage du reçu (SP-34).
class EcranVenteTerminee extends StatelessWidget {
  const EcranVenteTerminee({super.key, required this.resultat});

  final ResultatVente resultat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icone, couleur, texte) = switch (resultat.etat) {
      EtatEnvoi.appliquee => (
        Icons.check_circle,
        theme.colorScheme.primary,
        'Vente enregistrée.',
      ),
      EtatEnvoi.enAttente => (
        Icons.cloud_off,
        theme.colorScheme.tertiary,
        'Vente enregistrée sur le téléphone. Elle sera envoyée au retour du réseau.',
      ),
      EtatEnvoi.rejetee => (
        Icons.error,
        theme.colorScheme.error,
        'Le serveur a refusé cette vente (${resultat.motif ?? 'motif inconnu'}). '
            'Le gérant la verra dans « Opérations à vérifier ».',
      ),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icone, size: 72, color: couleur),
              const SizedBox(height: 16),
              Text(
                'Reçu ${resultat.numero}',
                key: const ValueKey('numero-recu'),
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              Text(
                formaterFcfa(resultat.total),
                style: theme.textTheme.displaySmall,
                textAlign: TextAlign.center,
              ),
              if (resultat.rendu > 0)
                Text(
                  'À rendre : ${formaterFcfa(resultat.rendu)}',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: 16),
              Text(
                texte,
                key: const ValueKey('etat-envoi'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              BoutonsPartageRecu(recu: resultat.recu),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('nouvelle-vente'),
                onPressed: () => context.go(Routes.caisse),
                child: const Text('Nouvelle vente'),
              ),
              TextButton(
                onPressed: () => context.go(Routes.accueil),
                child: const Text("Retour à l'accueil"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
