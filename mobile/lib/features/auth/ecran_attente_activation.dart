import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/widgets.dart';

/// Pilote : les comptes sont activés à la main par l'équipe SuguPredict (décision du sprint 0).
class EcranAttenteActivation extends StatelessWidget {
  const EcranAttenteActivation({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: PageFormulaire(
        children: [
          Icon(Icons.hourglass_top, size: 56, color: theme.colorScheme.primary),
          Text(
            'Compte créé',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const Text(
            "L'équipe SuguPredict va vous appeler pour confirmer votre numéro et activer votre "
            'compte. Vous pourrez ensuite vous connecter.',
            textAlign: TextAlign.center,
          ),
          FilledButton(
            onPressed: () => context.go(Routes.connexion),
            child: const Text('Retour à la connexion'),
          ),
        ],
      ),
    );
  }
}
