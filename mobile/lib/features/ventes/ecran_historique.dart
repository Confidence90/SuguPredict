import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/ventes.dart';
import '../../state/tiers.dart';

/// M10 — Historique des ventes d'une journée : celles du téléphone pas encore envoyées, puis
/// celles du serveur (le caissier ne voit que les siennes, le gérant toutes).
class EcranHistorique extends ConsumerStatefulWidget {
  const EcranHistorique({super.key});

  @override
  ConsumerState<EcranHistorique> createState() => _EcranHistoriqueState();
}

class _EcranHistoriqueState extends ConsumerState<EcranHistorique> {
  DateTime _jour = DateTime.now().toUtc();

  String get _cle => DateFormat('yyyy-MM-dd').format(_jour);

  bool get _aujourdhui =>
      _cle == DateFormat('yyyy-MM-dd').format(DateTime.now().toUtc());

  void _decaler(int jours) =>
      setState(() => _jour = _jour.add(Duration(days: jours)));

  @override
  Widget build(BuildContext context) {
    final enAttente = ref.watch(ventesEnAttenteProvider).value ?? const [];
    final serveur = ref.watch(ventesServeurProvider(_cle));
    final locales = [
      for (final v in enAttente)
        if (DateFormat('yyyy-MM-dd').format(v.date.toUtc()) == _cle) v,
    ];
    final distantes = serveur.value ?? const <VenteHistorique>[];
    final idsLocaux = {for (final v in locales) v.id};
    final ventes = [
      ...locales,
      for (final v in distantes)
        if (!idsLocaux.contains(v.id)) v,
    ];
    final total = ventes
        .where((v) => !v.annulee)
        .fold(0, (s, v) => s + v.totalNet);

    return Scaffold(
      appBar: AppBar(title: const Text('Ventes')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(ventesServeurProvider(_cle).future),
        child: ListView(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Jour précédent',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _decaler(-1),
                ),
                Text(
                  _aujourdhui ? "Aujourd'hui" : formaterDate(_jour),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                IconButton(
                  tooltip: 'Jour suivant',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _aujourdhui ? null : () => _decaler(1),
                ),
              ],
            ),
            ListTile(
              title: Text('${ventes.where((v) => !v.annulee).length} vente(s)'),
              trailing: Text(
                formaterFcfa(total),
                key: const ValueKey('total-jour'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (serveur case AsyncError(:final error))
              Card(
                key: const ValueKey('historique-hors-ligne'),
                margin: const EdgeInsets.all(12),
                child: ListTile(
                  leading: const Icon(Icons.cloud_off),
                  title: Text(
                    estErreurReseau(error)
                        ? 'Hors ligne : seules les ventes de ce téléphone sont affichées.'
                        : 'Lecture des ventes du serveur impossible.',
                  ),
                ),
              ),
            if (serveur.isLoading && distantes.isEmpty)
              const LinearProgressIndicator(),
            for (final v in ventes)
              ListTile(
                key: ValueKey('vente-${v.id}'),
                leading: Icon(
                  v.annulee
                      ? Icons.block
                      : v.enAttente
                      ? Icons.cloud_upload_outlined
                      : Icons.receipt,
                ),
                title: Text('${v.numero} · ${formaterFcfa(v.totalNet)}'),
                subtitle: Text(
                  [
                    DateFormat('HH:mm').format(v.date.toUtc()),
                    if (v.enAttente) 'en attente d\'envoi',
                    if (v.annulee) 'annulée',
                    if (v.montantCredit > 0)
                      'crédit ${formaterFcfa(v.montantCredit)}',
                    ?v.caissier,
                  ].join(' · '),
                ),
                onTap: () => context.push(Routes.detailVente, extra: v),
              ),
            if (ventes.isEmpty && !serveur.isLoading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Aucune vente ce jour-là.',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
