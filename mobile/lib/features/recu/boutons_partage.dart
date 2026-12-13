import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../domain/recu.dart';
import 'impression.dart';
import 'partage_recu.dart';

/// Reçu en texte (SMS, WhatsApp), en PDF, ou imprimé en Bluetooth (SP-36).
class BoutonsPartageRecu extends ConsumerWidget {
  const BoutonsPartageRecu({super.key, required this.recu});

  final Recu recu;

  Future<void> _partager(BuildContext context, bool pdf) async {
    try {
      await partagerRecu(recu, pdf: pdf);
    } catch (e) {
      if (context.mounted) afficherErreurTexte(context, 'Partage impossible.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('partager-texte'),
              icon: const Icon(Icons.sms_outlined),
              label: const Text('Reçu texte'),
              onPressed: () => _partager(context, false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              key: const ValueKey('partager-pdf'),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Reçu PDF'),
              onPressed: () => _partager(context, true),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        key: const ValueKey('imprimer-recu'),
        icon: const Icon(Icons.print_outlined),
        label: const Text('Imprimer'),
        onPressed: () => imprimerRecu(context, ref, recu),
      ),
    ],
  );
}
