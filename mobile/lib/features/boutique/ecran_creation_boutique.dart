import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/erreurs.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// M03 — Création de la boutique ; la personne en devient le gérant (SP-11).
class EcranCreationBoutique extends ConsumerStatefulWidget {
  const EcranCreationBoutique({super.key});

  @override
  ConsumerState<EcranCreationBoutique> createState() =>
      _EcranCreationBoutiqueState();
}

class _EcranCreationBoutiqueState extends ConsumerState<EcranCreationBoutique> {
  final _formulaire = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _adresse = TextEditingController();
  final _telephone = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _nom.dispose();
    _adresse.dispose();
    _telephone.dispose();
    super.dispose();
  }

  Future<void> _creer() async {
    if (!_formulaire.currentState!.validate()) return;
    setState(() => _enCours = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .creerBoutique(
            nom: _nom.text.trim(),
            adresse: _adresse.text.trim(),
            telephone: _telephone.text.trim().isEmpty
                ? ''
                : normaliserTelephone(_telephone.text)!,
          );
    } on ErreurApi catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ma boutique'),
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
              'Les montants seront en FCFA et les heures à l’heure de Bamako.',
            ),
            TextFormField(
              controller: _nom,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nom de la boutique',
              ),
              validator: validerObligatoire,
            ),
            TextFormField(
              controller: _adresse,
              decoration: const InputDecoration(
                labelText: 'Adresse (facultatif)',
                hintText: 'Quartier, rue, repère',
              ),
            ),
            TextFormField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Téléphone de la boutique (facultatif)',
              ),
              validator: (v) =>
                  (v == null ||
                      v.trim().isEmpty ||
                      normaliserTelephone(v) != null)
                  ? null
                  : 'Numéro invalide.',
            ),
            BoutonPrincipal(
              libelle: 'Créer la boutique',
              enCours: _enCours,
              onPressed: _creer,
            ),
          ],
        ),
      ),
    );
  }
}
