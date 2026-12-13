import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/pin.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../domain/etat_session.dart';
import '../../state/donnees.dart';
import '../../state/session.dart';
import '../../state/tiers.dart';
import '../pin/clavier_pin.dart';

/// Saisie de la remise, en FCFA ou en pourcentage du total.
Future<int?> demanderRemise(
  BuildContext context, {
  required int totalBrut,
  required int initiale,
}) {
  final champ = TextEditingController(text: initiale > 0 ? '$initiale' : '');
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Remise'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('champ-remise'),
            controller: champ,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Montant de la remise',
              suffixText: 'FCFA',
              helperText: 'Total : ${formaterFcfa(totalBrut)}',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final pct in [5, 10, 15])
                ActionChip(
                  label: Text('$pct %'),
                  onPressed: () => champ.text = '${totalBrut * pct ~/ 100}',
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 0),
          child: const Text('Aucune remise'),
        ),
        FilledButton(
          key: const ValueKey('valider-remise'),
          onPressed: () {
            final v = int.tryParse(champ.text) ?? 0;
            if (v > totalBrut) {
              afficherErreurTexte(context, 'La remise dépasse le total.');
              return;
            }
            Navigator.pop(context, v);
          },
          child: const Text('Appliquer'),
        ),
      ],
    ),
  );
}

/// SP-31 — Le gérant tape son PIN sur le téléphone du caissier. La vérification se fait sans
/// réseau, avec l'empreinte reçue à la synchronisation. Renvoie le gérant qui autorise.
Future<MembreLocal?> autorisationGerant(
  BuildContext context,
  List<MembreLocal> gerants,
) {
  return showModalBottomSheet<MembreLocal>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AutorisationGerant(gerants: gerants),
  );
}

class _AutorisationGerant extends StatefulWidget {
  const _AutorisationGerant({required this.gerants});

  final List<MembreLocal> gerants;

  @override
  State<_AutorisationGerant> createState() => _AutorisationGerantState();
}

class _AutorisationGerantState extends State<_AutorisationGerant> {
  static const essaisMax = 5;
  late MembreLocal _gerant = widget.gerants.first;
  int _echecs = 0;

  void _verifier(String pin) {
    if (EmpreintePin.verifier(pin, _gerant.pinEmpreinte ?? '')) {
      Navigator.pop(context, _gerant);
      return;
    }
    setState(() => _echecs++);
    if (_echecs >= essaisMax) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Remise au-delà du plafond',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (widget.gerants.length > 1)
              DropdownButton<MembreLocal>(
                value: _gerant,
                onChanged: (g) => setState(() => _gerant = g!),
                items: [
                  for (final g in widget.gerants)
                    DropdownMenuItem(value: g, child: Text(g.nom)),
                ],
              )
            else
              Text(_gerant.nom),
            ClavierPin(
              key: const ValueKey('pin-gerant'),
              message: 'PIN du gérant',
              erreur: _echecs > 0,
              onComplet: _verifier,
            ),
            if (_echecs > 0)
              Text(
                'PIN incorrect (${essaisMax - _echecs} essai(s) restant(s)).',
                key: const ValueKey('pin-gerant-erreur'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}

/// SP-33 — Choix du client d'une vente à crédit, avec création sur place.
Future<Client?> choisirClient(BuildContext context) =>
    showModalBottomSheet<Client>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          const FractionallySizedBox(heightFactor: 0.85, child: _ChoixClient()),
    );

class _ChoixClient extends ConsumerStatefulWidget {
  const _ChoixClient();

  @override
  ConsumerState<_ChoixClient> createState() => _ChoixClientState();
}

class _ChoixClientState extends ConsumerState<_ChoixClient> {
  String _recherche = '';

  Future<void> _nouveau() async {
    final client = await nouveauClient(context, ref, nom: _recherche);
    if (client != null && mounted) Navigator.pop(context, client);
  }

  @override
  Widget build(BuildContext context) {
    final clients = ref.watch(rechercheClientsProvider(_recherche));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            key: const ValueKey('recherche-client'),
            autofocus: true,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Nom ou téléphone du client',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _recherche = v),
          ),
        ),
        ListTile(
          key: const ValueKey('nouveau-client'),
          leading: const Icon(Icons.person_add),
          title: const Text('Nouveau client'),
          onTap: _nouveau,
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (clients) {
            AsyncData(:final value) => ListView(
              children: [
                for (final c in value)
                  ListTile(
                    key: ValueKey('client-${c.id}'),
                    title: Text(c.nom),
                    subtitle: Text(
                      [
                        if (c.telephone.isNotEmpty) c.telephone,
                        'Doit ${formaterFcfa(c.solde)}',
                        if (c.plafondCredit != null)
                          'plafond ${formaterFcfa(c.plafondCredit!)}',
                      ].join(' · '),
                    ),
                    onTap: () => Navigator.pop(context, c),
                  ),
              ],
            ),
            AsyncError() => const Center(child: Text('Lecture impossible.')),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ],
    );
  }
}

/// Formulaire de création d'un client ; enregistré sur le téléphone puis synchronisé.
Future<Client?> nouveauClient(
  BuildContext context,
  WidgetRef ref, {
  String nom = '',
}) async {
  final nomC = TextEditingController(text: nom);
  final tel = TextEditingController();
  final plafond = TextEditingController();
  final valider = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Nouveau client'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('client-nom'),
            controller: nomC,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          TextField(
            controller: tel,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Téléphone (facultatif)',
            ),
          ),
          TextField(
            controller: plafond,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Plafond de crédit (facultatif)',
              suffixText: 'FCFA',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('client-enregistrer'),
          onPressed: () {
            if (nomC.text.trim().isEmpty) return;
            Navigator.pop(context, true);
          },
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
  final session = ref.read(sessionProvider);
  if (valider != true || session is! MembreConnecte) return null;
  final client = await ref
      .read(serviceOperationsProvider)
      .creerClient(
        session.membre,
        nom: nomC.text,
        telephone: tel.text,
        plafondCredit: int.tryParse(plafond.text),
      );
  ref.read(synchroProvider.notifier).apresOperation();
  return client;
}
