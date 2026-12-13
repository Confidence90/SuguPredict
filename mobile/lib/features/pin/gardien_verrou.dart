import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/etat_session.dart';
import '../../state/session.dart';
import '../../state/verrou.dart';
import 'clavier_pin.dart';

/// Entoure toute l'application : note chaque contact avec l'écran, verrouille après
/// l'inactivité réglée ou au retour d'arrière-plan, et affiche l'écran de déverrouillage.
class GardienVerrou extends ConsumerStatefulWidget {
  const GardienVerrou({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GardienVerrou> createState() => _GardienVerrouState();
}

class _GardienVerrouState extends ConsumerState<GardienVerrou>
    with WidgetsBindingObserver {
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _minuteur = Timer.periodic(
      const Duration(seconds: 15),
      (_) => ref.read(verrouProvider.notifier).verifierInactivite(),
    );
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.resumed) {
      ref.read(verrouProvider.notifier).verifierInactivite();
    }
  }

  @override
  Widget build(BuildContext context) {
    final verrou = ref.watch(verrouProvider);
    final session = ref.watch(sessionProvider);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => ref.read(verrouProvider.notifier).activite(),
      child: Stack(
        children: [
          widget.child,
          if (verrou.verrouille && session is MembreConnecte)
            // Au-dessus du navigateur : une couche Overlay propre sert aux infobulles.
            Positioned.fill(
              child: Overlay(
                initialEntries: [
                  OverlayEntry(
                    builder: (_) =>
                        EcranVerrou(nom: session.utilisateur.nomComplet),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EcranVerrou extends ConsumerStatefulWidget {
  const EcranVerrou({super.key, required this.nom});

  final String nom;

  @override
  ConsumerState<EcranVerrou> createState() => _EcranVerrouState();
}

class _EcranVerrouState extends ConsumerState<EcranVerrou> {
  bool _erreur = false;

  @override
  Widget build(BuildContext context) {
    final verrou = ref.watch(verrouProvider);
    final restants = VerrouNotifier.essaisMax - verrou.echecs;
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('ecran-verrou'),
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock, size: 48, color: theme.colorScheme.primary),
                const SizedBox(height: 8),
                Text(widget.nom, style: theme.textTheme.titleLarge),
                const SizedBox(height: 16),
                ClavierPin(
                  erreur: _erreur,
                  message: _erreur
                      ? 'Code incorrect. ${restants > 1 ? '$restants essais restants' : 'Dernier essai'}.'
                      : 'Tapez votre code PIN.',
                  onComplet: (pin) async {
                    final ok = await ref
                        .read(verrouProvider.notifier)
                        .deverrouiller(pin);
                    if (mounted) setState(() => _erreur = !ok);
                  },
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(sessionProvider.notifier).deconnexion(),
                  child: const Text(
                    'Code oublié ? Se reconnecter avec le mot de passe',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
