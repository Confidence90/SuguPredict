import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/erreurs.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../state/session.dart';

class EcranConnexion extends ConsumerStatefulWidget {
  const EcranConnexion({super.key});

  @override
  ConsumerState<EcranConnexion> createState() => _EcranConnexionState();
}

class _EcranConnexionState extends ConsumerState<EcranConnexion> {
  final _formulaire = GlobalKey<FormState>();
  final _telephone = TextEditingController();
  final _motDePasse = TextEditingController();
  bool _enCours = false;
  ErreurApi? _erreur;

  @override
  void dispose() {
    _telephone.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _seConnecter() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .connexion(
            telephone: normaliserTelephone(_telephone.text)!,
            motDePasse: _motDePasse.text,
          );
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final messageSession = session is Deconnecte ? session.message : null;
    final theme = Theme.of(context);

    return Scaffold(
      body: Form(
        key: _formulaire,
        child: PageFormulaire(
          children: [
            Text(
              'SuguPredict',
              style: theme.textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            Text(
              'Ventes, stock et dettes de votre boutique',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            if (messageSession != null) _Bandeau(messageSession),
            TextFormField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Numéro de téléphone',
                hintText: '76 12 34 56',
              ),
              validator: (v) => normaliserTelephone(v ?? '') == null
                  ? 'Numéro invalide.'
                  : null,
            ),
            TextFormField(
              controller: _motDePasse,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Mot de passe'),
              validator: validerObligatoire,
              onFieldSubmitted: (_) => _seConnecter(),
            ),
            if (_erreur != null) _Bandeau(_erreur!.message),
            BoutonPrincipal(
              libelle: 'Se connecter',
              enCours: _enCours,
              onPressed: _seConnecter,
            ),
            TextButton(
              onPressed: () => context.push(Routes.inscription),
              child: const Text('Nouveau gérant ? Créer un compte'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: couleurs.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(message, style: TextStyle(color: couleurs.onErrorContainer)),
    );
  }
}
