import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../domain/rapports.dart';
import '../../state/session.dart';

/// Ouvre un lien externe ; remplaçable dans les tests.
typedef OuvrirLien = Future<bool> Function(Uri lien);

Future<bool> _ouvrir(Uri lien) =>
    launchUrl(lien, mode: LaunchMode.externalApplication);

/// M22 — Aide (SP-102) : WhatsApp du support avec l'identifiant de la boutique, et un guide
/// court des gestes du quotidien.
class EcranAide extends ConsumerWidget {
  const EcranAide({
    super.key,
    this.numeroSupport = supportWhatsapp,
    this.ouvrir = _ouvrir,
  });

  final String numeroSupport;
  final OuvrirLien ouvrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session is! MembreConnecte) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final lien = lienSupport(
      numeroSupport,
      boutiqueId: session.boutique.id,
      boutiqueNom: session.boutique.nom,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Aide')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            key: const ValueKey('contacter-support'),
            icon: const Icon(Icons.chat),
            label: const Text('Écrire au support sur WhatsApp'),
            onPressed: lien == null
                ? null
                : () async {
                    final ok = await ouvrir(lien);
                    if (!ok && context.mounted) {
                      afficherErreurTexte(
                        context,
                        "WhatsApp n'a pas pu s'ouvrir sur ce téléphone.",
                      );
                    }
                  },
          ),
          if (lien == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                "Le numéro du support n'est pas configuré dans cette version.",
                key: const ValueKey('support-non-configure'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              title: const Text('Identifiant de la boutique'),
              subtitle: SelectableText(
                session.boutique.id,
                key: const ValueKey('identifiant-boutique'),
              ),
              trailing: IconButton(
                tooltip: 'Copier',
                icon: const Icon(Icons.copy),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: session.boutique.id),
                  );
                  if (context.mounted) {
                    afficherErreurTexte(context, 'Identifiant copié.');
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Questions fréquentes', style: theme.textTheme.titleMedium),
          for (final (question, reponse) in _faq)
            ExpansionTile(
              title: Text(question),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedAlignment: Alignment.centerLeft,
              children: [Text(reponse)],
            ),
        ],
      ),
    );
  }
}

const _faq = [
  (
    'Puis-je vendre sans réseau ?',
    'Oui. Les ventes restent sur le téléphone et partent seules au retour du réseau. '
        "L'accueil indique combien d'opérations attendent.",
  ),
  (
    "Un produit n'a plus de stock mais je l'ai vendu",
    "La vente est gardée : le stock devient négatif. Faites une réception ou un "
        'ajustement pour corriger.',
  ),
  (
    'Comment clôturer la caisse le soir ?',
    'Ouvrez « Clôture de caisse » avec du réseau, comptez les billets et les pièces, '
        "saisissez le montant : l'écart s'affiche avant de valider.",
  ),
  (
    "Une opération est marquée « refusée »",
    "Le gérant la voit dans « Opérations à vérifier », avec le motif. Rien n'est "
        'perdu : corrigez puis saisissez-la de nouveau.',
  ),
  (
    "J'ai oublié mon mot de passe",
    'Écrivez au support avec ce bouton : il vous donnera un mot de passe provisoire '
        'à changer à la connexion.',
  ),
];
