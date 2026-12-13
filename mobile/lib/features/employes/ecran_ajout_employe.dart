import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/erreurs.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../domain/modeles.dart';
import '../../state/fournisseurs.dart';

/// Ajout d'un employé avec son propre compte (SP-12) : jamais de compte partagé.
class EcranAjoutEmploye extends ConsumerStatefulWidget {
  const EcranAjoutEmploye({super.key});

  @override
  ConsumerState<EcranAjoutEmploye> createState() => _EcranAjoutEmployeState();
}

class _EcranAjoutEmployeState extends ConsumerState<EcranAjoutEmploye> {
  final _formulaire = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _telephone = TextEditingController();
  final _motDePasse = TextEditingController();
  Role _role = Role.caissier;
  bool _enCours = false;
  ErreurApi? _erreur;

  @override
  void dispose() {
    _nom.dispose();
    _telephone.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _ajouter() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await ref
          .read(apiProvider)
          .ajouterEmploye(
            telephone: normaliserTelephone(_telephone.text)!,
            nomComplet: _nom.text.trim(),
            role: _role,
            motDePasseProvisoire: _motDePasse.text.isEmpty
                ? null
                : _motDePasse.text,
          );
      if (mounted) context.pop(true);
    } on ErreurApi catch (e) {
      if (mounted) setState(() => _erreur = e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un employé')),
      body: Form(
        key: _formulaire,
        child: PageFormulaire(
          children: [
            TextFormField(
              controller: _nom,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom complet'),
              validator: validerObligatoire,
            ),
            TextFormField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Numéro de téléphone',
                errorText: _erreur?.champ('telephone'),
              ),
              validator: (v) => normaliserTelephone(v ?? '') == null
                  ? 'Numéro invalide.'
                  : null,
            ),
            DropdownButtonFormField<Role>(
              isExpanded: true,
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Rôle'),
              items: [
                for (final r in Role.values)
                  DropdownMenuItem(value: r, child: Text(r.libelle)),
              ],
              onChanged: (r) => setState(() => _role = r ?? _role),
            ),
            TextFormField(
              controller: _motDePasse,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Mot de passe provisoire',
                helperText:
                    "Obligatoire si la personne n'a pas encore de compte. "
                    'Elle devra le changer à sa première connexion.',
                helperMaxLines: 2,
                errorText: _erreur?.champ('mot_de_passe_provisoire'),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? null : validerMotDePasse(v),
            ),
            if (_erreur != null && _erreur!.champs.isEmpty)
              Text(
                _erreur!.message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            BoutonPrincipal(
              libelle: 'Ajouter',
              enCours: _enCours,
              onPressed: _ajouter,
            ),
          ],
        ),
      ),
    );
  }
}
