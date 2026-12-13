import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../domain/etat_session.dart';
import '../../domain/panier.dart';
import '../../domain/permissions.dart';
import '../../state/donnees.dart';
import '../../state/gestion.dart';
import '../../state/session.dart';

/// M17 — Dettes clients (SP-51) : débiteurs par montant dû ou par ancienneté.
class EcranDettes extends ConsumerStatefulWidget {
  const EcranDettes({super.key});

  @override
  ConsumerState<EcranDettes> createState() => _EcranDettesState();
}

class _EcranDettesState extends ConsumerState<EcranDettes> {
  bool _parAnciennete = false;

  @override
  Widget build(BuildContext context) {
    final debiteurs =
        ref.watch(debiteursProvider(_parAnciennete)).value ?? const <Client>[];
    final total = debiteurs.fold(0, (s, c) => s + c.solde);
    return Scaffold(
      appBar: AppBar(title: const Text('Dettes clients')),
      body: ListView(
        children: [
          ListTile(
            title: Text(
              'On vous doit ${formaterFcfa(total)}',
              key: const ValueKey('total-dettes'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text('${debiteurs.length} client(s)'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<bool>(
              key: const ValueKey('tri-dettes'),
              segments: const [
                ButtonSegment(value: false, label: Text('Par montant')),
                ButtonSegment(value: true, label: Text('Plus anciennes')),
              ],
              selected: {_parAnciennete},
              onSelectionChanged: (s) =>
                  setState(() => _parAnciennete = s.first),
            ),
          ),
          for (final c in debiteurs)
            ListTile(
              key: ValueKey('debiteur-${c.id}'),
              title: Text(c.nom),
              subtitle: Text(
                [
                  if (c.telephone.isNotEmpty) c.telephone,
                  if (c.detteDepuis != null)
                    'doit depuis le ${formaterDate(c.detteDepuis!)}',
                ].join(' · '),
              ),
              trailing: Text(formaterFcfa(c.solde)),
              onTap: () => context.push('${Routes.dettes}/${c.id}'),
            ),
          if (debiteurs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'Personne ne vous doit d\'argent.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

/// Fiche d'un client débiteur et remboursement (SP-52).
class EcranClientDette extends ConsumerWidget {
  const EcranClientDette({super.key, required this.clientId});

  final String clientId;

  Future<void> _rembourser(
    BuildContext context,
    WidgetRef ref,
    Client client,
  ) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final champ = TextEditingController(
      text: client.solde > 0 ? '${client.solde}' : '',
    );
    var mode = ModeReglement.especes;
    final montant = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Remboursement'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const ValueKey('montant-remboursement'),
                controller: champ,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Montant remboursé',
                  suffixText: 'FCFA',
                  helperText: 'Dette : ${formaterFcfa(client.solde)}',
                ),
              ),
              DropdownButtonFormField<ModeReglement>(
                isExpanded: true,
                initialValue: mode,
                decoration: const InputDecoration(labelText: 'Mode'),
                items: [
                  for (final m in ModeReglement.values)
                    DropdownMenuItem(value: m, child: Text(m.libelle)),
                ],
                onChanged: (m) => setState(() => mode = m!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('valider-remboursement'),
              onPressed: () {
                final v = int.tryParse(champ.text) ?? 0;
                if (v > 0) Navigator.pop(context, v);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (montant == null) return;
    try {
      await ref
          .read(serviceOperationsProvider)
          .enregistrerRemboursement(
            session.membre,
            clientId: client.id,
            montant: montant,
            mode: mode,
          );
      ref.read(synchroProvider.notifier).apresOperation();
      if (!context.mounted) return;
      final recu = texteRecuRemboursement(
        boutique: session.boutique.nom,
        client: client.nom,
        montant: montant,
        mode: mode,
        resteDu: client.solde - montant,
        date: DateTime.now(),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Remboursement de ${formaterFcfa(montant)} enregistré.',
          ),
          action: SnackBarAction(
            label: 'Partager le reçu',
            onPressed: () => SharePlus.instance.share(ShareParams(text: recu)),
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(clientSurveilleProvider(clientId)).value;
    final session = ref.watch(sessionProvider);
    if (client == null) return Scaffold(appBar: AppBar());
    final peut =
        session is MembreConnecte &&
        session.peut(Droit.remboursementsEnregistrer);
    return Scaffold(
      appBar: AppBar(title: Text(client.nom)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(
            title: const Text('Doit'),
            trailing: Text(
              formaterFcfa(client.solde),
              key: const ValueKey('solde-client'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (client.detteDepuis != null)
            ListTile(
              title: const Text('Depuis le'),
              trailing: Text(formaterDate(client.detteDepuis!)),
            ),
          if (client.plafondCredit != null)
            ListTile(
              title: const Text('Plafond de crédit'),
              trailing: Text(formaterFcfa(client.plafondCredit!)),
            ),
          if (client.telephone.isNotEmpty)
            ListTile(
              title: const Text('Téléphone'),
              trailing: Text(client.telephone),
            ),
        ],
      ),
      bottomNavigationBar: peut
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: BoutonPrincipal(
                  key: const ValueKey('rembourser'),
                  libelle: 'Enregistrer un remboursement',
                  onPressed: () => _rembourser(context, ref, client),
                ),
              ),
            )
          : null,
    );
  }
}

/// Reçu de remboursement, à envoyer par SMS ou WhatsApp (SP-52).
String texteRecuRemboursement({
  required String boutique,
  required String client,
  required int montant,
  required ModeReglement mode,
  required int resteDu,
  required DateTime date,
}) => [
  boutique,
  'Reçu de remboursement — ${formaterDateHeure(date)}',
  '',
  'Client : $client',
  'Montant reçu (${mode.libelle}) : ${formaterFcfa(montant)}',
  resteDu > 0 ? 'Reste dû : ${formaterFcfa(resteDu)}' : 'Dette soldée.',
  '',
  'Merci !',
].join('\n');
