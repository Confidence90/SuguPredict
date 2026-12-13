import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/erreurs.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// M01 — Inscription du gérant (SP-10).
class EcranInscription extends ConsumerStatefulWidget {
  const EcranInscription({super.key});

  @override
  ConsumerState<EcranInscription> createState() => _EcranInscriptionState();
}

class _EcranInscriptionState extends ConsumerState<EcranInscription> {
  final _formulaire = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _telephone = TextEditingController();
  final _motDePasse = TextEditingController();
  bool _enCours = false;
  ErreurApi? _erreur;

  @override
  void dispose() {
    _nom.dispose();
    _telephone.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _inscrire() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    final telephone = normaliserTelephone(_telephone.text)!;
    try {
      final resultat = await ref
          .read(sessionProvider.notifier)
          .inscription(
            telephone: telephone,
            nomComplet: _nom.text.trim(),
            motDePasse: _motDePasse.text,
          );
      if (!mounted) return;
      if (resultat.enAttenteActivation) {
        context.go(Routes.attenteActivation);
      } else {
        context.go(
          Uri(
            path: Routes.verification,
            queryParameters: {'telephone': telephone},
          ).toString(),
        );
      }
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Créer un compte gérant')),
      body: Form(
        key: _formulaire,
        child: PageFormulaire(
          children: [
            TextFormField(
              controller: _nom,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nom complet',
                errorText: _erreur?.champ('nom_complet'),
              ),
              validator: validerObligatoire,
            ),
            TextFormField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Numéro de téléphone',
                hintText: '76 12 34 56',
                errorText: _erreur?.champ('telephone'),
              ),
              validator: (v) => normaliserTelephone(v ?? '') == null
                  ? 'Numéro invalide.'
                  : null,
            ),
            TextFormField(
              controller: _motDePasse,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                helperText:
                    'Au moins 8 caractères, pas uniquement des chiffres.',
                errorText: _erreur?.champ('mot_de_passe'),
              ),
              validator: validerMotDePasse,
            ),
            TextFormField(
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmer le mot de passe',
              ),
              validator: (v) =>
                  v != _motDePasse.text ? 'Les mots de passe diffèrent.' : null,
            ),
            if (_erreur != null && _erreur!.champs.isEmpty)
              Text(
                _erreur!.message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            BoutonPrincipal(
              libelle: 'Créer mon compte',
              enCours: _enCours,
              onPressed: _inscrire,
            ),
          ],
        ),
      ),
    );
  }
}
