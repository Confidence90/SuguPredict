import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/erreurs.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// Changement obligatoire du mot de passe provisoire donné par le gérant (SP-12).
class EcranMotDePasse extends ConsumerStatefulWidget {
  const EcranMotDePasse({super.key});

  @override
  ConsumerState<EcranMotDePasse> createState() => _EcranMotDePasseState();
}

class _EcranMotDePasseState extends ConsumerState<EcranMotDePasse> {
  final _formulaire = GlobalKey<FormState>();
  final _ancien = TextEditingController();
  final _nouveau = TextEditingController();
  bool _enCours = false;
  ErreurApi? _erreur;

  @override
  void dispose() {
    _ancien.dispose();
    _nouveau.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .changerMotDePasse(ancien: _ancien.text, nouveau: _nouveau.text);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Choisir votre mot de passe'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(sessionProvider.notifier).deconnexion(),
          ),
        ],
      ),
      body: Form(
        key: _formulaire,
        child: PageFormulaire(
          children: [
            const Text(
              'Remplacez le mot de passe provisoire donné par votre gérant.',
            ),
            TextFormField(
              controller: _ancien,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Mot de passe provisoire',
              ),
              validator: validerObligatoire,
            ),
            TextFormField(
              controller: _nouveau,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Nouveau mot de passe',
                errorText: _erreur?.champ('nouveau_mot_de_passe'),
              ),
              validator: validerMotDePasse,
            ),
            TextFormField(
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmer le nouveau mot de passe',
              ),
              validator: (v) =>
                  v != _nouveau.text ? 'Les mots de passe diffèrent.' : null,
            ),
            if (_erreur != null && _erreur!.champs.isEmpty)
              Text(
                _erreur!.message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            BoutonPrincipal(
              libelle: 'Enregistrer',
              enCours: _enCours,
              onPressed: _valider,
            ),
          ],
        ),
      ),
    );
  }
}
