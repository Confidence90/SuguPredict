import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../data/impression/imprimante.dart';
import '../../domain/recu.dart';
import '../../domain/ticket_escpos.dart';

/// SP-36 — Imprime le reçu sur l'imprimante du téléphone ; la fait choisir la première fois.
Future<void> imprimerRecu(
  BuildContext context,
  WidgetRef ref,
  Recu recu,
) async {
  final service = ref.read(serviceImpressionProvider);
  var imprimante = await service.imprimanteChoisie();
  if (imprimante == null) {
    if (!context.mounted) return;
    imprimante = await _choisir(context, ref);
  }
  if (imprimante == null || !context.mounted) return;
  try {
    await service.imprimer(imprimante, ticketEscPos(recu));
    if (context.mounted) afficherErreurTexte(context, 'Reçu imprimé.');
  } on ErreurImpression catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(e.message),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: "Changer d'imprimante",
            onPressed: () async {
              final autre = await _choisir(context, ref);
              if (autre != null && context.mounted) {
                await imprimerRecu(context, ref, recu);
              }
            },
          ),
        ),
      );
  }
}

Future<AppareilBluetooth?> _choisir(BuildContext context, WidgetRef ref) async {
  if (!context.mounted) return null;
  final choix = await showDialog<AppareilBluetooth>(
    context: context,
    builder: (_) => const DialogueImprimante(),
  );
  if (choix != null) await ref.read(serviceImpressionProvider).choisir(choix);
  return choix;
}

/// Liste des imprimantes appairées au téléphone, avec une page d'essai.
class DialogueImprimante extends ConsumerStatefulWidget {
  const DialogueImprimante({super.key});

  @override
  ConsumerState<DialogueImprimante> createState() => _DialogueImprimanteState();
}

class _DialogueImprimanteState extends ConsumerState<DialogueImprimante> {
  late Future<List<AppareilBluetooth>> _appareils = _lire();
  String? _message;

  Future<List<AppareilBluetooth>> _lire() =>
      ref.read(serviceImpressionProvider).imprimantesDisponibles();

  Future<void> _essai(AppareilBluetooth a) async {
    setState(() => _message = 'Impression de la page d\'essai…');
    try {
      await ref
          .read(serviceImpressionProvider)
          .imprimer(a, pageEssaiEscPos(a.nom));
      if (mounted) {
        setState(() => _message = 'Page d\'essai envoyée à ${a.nom}.');
      }
    } on ErreurImpression catch (e) {
      if (mounted) setState(() => _message = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Choisir l\'imprimante'),
      content: SizedBox(
        width: double.maxFinite,
        child: FutureBuilder(
          future: _appareils,
          builder: (context, etat) {
            if (etat.hasError) {
              final e = etat.error;
              return Text(
                e is ErreurImpression ? e.message : 'Bluetooth indisponible.',
                key: const ValueKey('imprimante-erreur'),
              );
            }
            if (!etat.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final liste = etat.data!;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (liste.isEmpty)
                  const Text('Aucun appareil appairé à ce téléphone.'),
                for (final a in liste)
                  ListTile(
                    key: ValueKey('imprimante-${a.adresse}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.print_outlined),
                    title: Text(a.nom),
                    subtitle: Text(a.adresse),
                    trailing: IconButton(
                      key: ValueKey('essai-${a.adresse}'),
                      tooltip: 'Page d\'essai',
                      icon: const Icon(Icons.receipt_outlined),
                      onPressed: () => _essai(a),
                    ),
                    onTap: () => Navigator.pop(context, a),
                  ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _message!,
                      key: const ValueKey('imprimante-message'),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Imprimante absente ? Allumez-la, puis dans les réglages Bluetooth du '
                  'téléphone appairez « ZJ-5802LD » ou « BlueTooth Printer » '
                  '(code 0000 ou 1234).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            _message = null;
            _appareils = _lire();
          }),
          child: const Text('Actualiser'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}
