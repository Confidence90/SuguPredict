import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pin.dart';
import '../../core/widgets.dart';
import '../../state/verrou.dart';
import 'clavier_pin.dart';

/// Réglage du code PIN (SP-14) : choisir, changer ou supprimer le PIN, délai de verrouillage.
class EcranPin extends ConsumerStatefulWidget {
  const EcranPin({super.key});

  @override
  ConsumerState<EcranPin> createState() => _EcranPinState();
}

class _EcranPinState extends ConsumerState<EcranPin> {
  bool _saisie = false;
  String? _premier;
  String? _message;
  bool _erreur = false;

  Future<void> _surPin(String pin) async {
    if (_premier == null) {
      final erreur = EmpreintePin.valider(pin);
      setState(() {
        _erreur = erreur != null;
        _message = erreur ?? 'Tapez le même code une seconde fois.';
        if (erreur == null) _premier = pin;
      });
      return;
    }
    if (pin != _premier) {
      setState(() {
        _premier = null;
        _erreur = true;
        _message = 'Les deux codes sont différents. Recommencez.';
      });
      return;
    }
    try {
      final envoye = await ref.read(verrouProvider.notifier).definirPin(pin);
      if (!mounted) return;
      afficherErreurTexte(
        context,
        envoye
            ? 'Code PIN enregistré.'
            : 'Code PIN enregistré sur ce téléphone (hors ligne).',
      );
      context.pop();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verrou = ref.watch(verrouProvider);
    if (_saisie || !verrou.pinDefini) {
      return Scaffold(
        appBar: AppBar(title: const Text('Choisir un code PIN')),
        body: Center(
          child: SingleChildScrollView(
            child: ClavierPin(
              message:
                  _message ??
                  'Choisissez 4 chiffres faciles à retenir pour vous seul.',
              erreur: _erreur,
              onComplet: _surPin,
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Code PIN')),
      body: ListView(
        children: [
          const ListTile(
            leading: Icon(Icons.lock),
            title: Text('Code PIN activé'),
            subtitle: Text(
              "L'application se verrouille quand le téléphone reste inutilisé.",
            ),
          ),
          ListTile(
            title: const Text('Verrouiller après'),
            trailing: DropdownButton<int>(
              key: const ValueKey('delai-verrou'),
              value: verrou.delai.inMinutes,
              items: [
                for (final m in VerrouNotifier.delaisPossibles)
                  DropdownMenuItem(value: m, child: Text('$m min')),
              ],
              onChanged: (m) =>
                  ref.read(verrouProvider.notifier).changerDelai(m!),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.password),
            title: const Text('Changer le code PIN'),
            onTap: () => setState(() {
              _saisie = true;
              _premier = null;
              _message = null;
            }),
          ),
          ListTile(
            leading: const Icon(Icons.lock_open),
            title: const Text('Supprimer le code PIN'),
            onTap: () => ref.read(verrouProvider.notifier).supprimerPin(),
          ),
        ],
      ),
    );
  }
}
