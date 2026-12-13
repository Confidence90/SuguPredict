import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/gestion.dart';
import '../../state/gestion.dart';

/// M21 — Opérations à vérifier (SP-64) : refusées par le serveur, avec motif et auteur.
/// En ligne : celles de toute la boutique ; hors ligne : celles de ce téléphone.
class EcranRejets extends ConsumerWidget {
  const EcranRejets({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serveur = ref.watch(rejetsServeurProvider);
    final locaux = ref.watch(rejetsLocauxProvider).value ?? const [];
    final rejets =
        serveur.value ??
        [
          for (final o in locaux)
            Rejet(
              type: o.type,
              motif: o.motif ?? 'inconnu',
              date: o.occurredAt,
              detail: o.detail,
            ),
        ];
    return Scaffold(
      appBar: AppBar(title: const Text('Opérations à vérifier')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(rejetsServeurProvider.future),
        child: ListView(
          children: [
            if (serveur.hasError)
              const Card(
                key: ValueKey('rejets-hors-ligne'),
                margin: EdgeInsets.all(12),
                child: ListTile(
                  leading: Icon(Icons.cloud_off),
                  title: Text(
                    'Hors ligne : seules les opérations de ce téléphone sont affichées.',
                  ),
                ),
              ),
            for (final r in rejets)
              ListTile(
                leading: const Icon(Icons.report_problem_outlined),
                title: Text('${r.libelleType} · ${r.libelleMotif}'),
                subtitle: Text(
                  [
                    DateFormat('dd/MM/yyyy HH:mm').format(r.date.toUtc()),
                    ?r.auteur,
                    if (r.detail != null) _resume(r.detail!),
                  ].join(' · '),
                ),
              ),
            if (rejets.isEmpty && !serveur.isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Aucune opération refusée.',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _resume(String detail) {
    try {
      final d = jsonDecode(detail);
      if (d is Map) {
        return d.values.expand((v) => v is List ? v : [v]).join(' ');
      }
    } catch (_) {}
    return detail.length > 120 ? '${detail.substring(0, 120)}…' : detail;
  }
}
