import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/erreurs.dart';
import '../../core/widgets.dart';
import '../../state/session.dart';

/// Saisie du code reçu par SMS. Pendant le pilote, aucun SMS n'est envoyé (activation
/// manuelle) : cet écran sert quand un fournisseur SMS sera branché.
class EcranVerification extends ConsumerStatefulWidget {
  const EcranVerification({super.key, required this.telephone});

  final String telephone;

  @override
  ConsumerState<EcranVerification> createState() => _EcranVerificationState();
}

class _EcranVerificationState extends ConsumerState<EcranVerification> {
  final _code = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verifier() async {
    if (!RegExp(r'^\d{6}$').hasMatch(_code.text)) return;
    setState(() => _enCours = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .verification(telephone: widget.telephone, code: _code.text);
    } on ErreurApi catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vérifier mon numéro')),
      body: PageFormulaire(
        children: [
          Text('Entrez le code à 6 chiffres envoyé au ${widget.telephone}.'),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            style: const TextStyle(fontSize: 28, letterSpacing: 8),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(counterText: ''),
            onSubmitted: (_) => _verifier(),
          ),
          BoutonPrincipal(
            libelle: 'Valider',
            enCours: _enCours,
            onPressed: _verifier,
          ),
        ],
      ),
    );
  }
}
