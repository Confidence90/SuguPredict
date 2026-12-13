import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/etat_session.dart';
import '../../domain/gestion.dart';
import '../../state/donnees.dart';
import '../../state/gestion.dart';
import '../../state/session.dart';
import '../catalogue/dialogues.dart';

/// M18 — Dépenses du mois (SP-50) : ajout, modification, suppression ; gérant seulement.
class EcranDepenses extends ConsumerStatefulWidget {
  const EcranDepenses({super.key});

  @override
  ConsumerState<EcranDepenses> createState() => _EcranDepensesState();
}

class _EcranDepensesState extends ConsumerState<EcranDepenses> {
  DateTime _mois = DateTime(DateTime.now().year, DateTime.now().month);

  String get _cle => DateFormat('yyyy-MM').format(_mois);

  Future<void> _saisir({Depense? existante}) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final resultat = await showDialog<_Saisie>(
      context: context,
      builder: (_) => _DialogueDepense(existante: existante),
    );
    if (resultat == null) return;
    try {
      await ref
          .read(serviceOperationsProvider)
          .enregistrerDepense(
            session.membre,
            id: existante?.id,
            categorie: resultat.supprimer ? null : resultat.categorie,
            montant: resultat.supprimer ? null : resultat.montant,
            date: resultat.supprimer ? null : resultat.date,
            note: resultat.supprimer ? null : resultat.note,
            archive: resultat.supprimer ? true : null,
          );
      ref.read(synchroProvider.notifier).apresOperation();
      ref.invalidate(depensesServeurProvider(_cle));
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final serveur = ref.watch(depensesServeurProvider(_cle));
    final locales = [
      for (final d
          in ref.watch(depensesEnAttenteProvider).value ?? const <Depense>[])
        if (DateFormat('yyyy-MM').format(d.date) == _cle) d,
    ];
    final idsLocaux = {for (final d in locales) d.id};
    final depenses = [
      ...locales,
      for (final d in serveur.value ?? const <Depense>[])
        if (!idsLocaux.contains(d.id)) d,
    ];
    final total = depenses.fold(0, (s, d) => s + d.montant);
    return Scaffold(
      appBar: AppBar(title: const Text('Dépenses')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('ajouter-depense'),
        icon: const Icon(Icons.add),
        label: const Text('Dépense'),
        onPressed: _saisir,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 80),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: 'Mois précédent',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(
                  () => _mois = DateTime(_mois.year, _mois.month - 1),
                ),
              ),
              Text(
                DateFormat('MM/yyyy').format(_mois),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                tooltip: 'Mois suivant',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => setState(
                  () => _mois = DateTime(_mois.year, _mois.month + 1),
                ),
              ),
            ],
          ),
          ListTile(
            title: Text(
              'Total : ${formaterFcfa(total)}',
              key: const ValueKey('total-depenses'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (serveur.error case final error?)
            Card(
              key: const ValueKey('depenses-hors-ligne'),
              margin: const EdgeInsets.all(12),
              child: ListTile(
                leading: const Icon(Icons.cloud_off),
                title: Text(
                  estErreurReseau(error)
                      ? 'Hors ligne : seules les dépenses de ce téléphone sont affichées.'
                      : 'Lecture des dépenses impossible.',
                ),
              ),
            ),
          for (final d in depenses)
            ListTile(
              key: ValueKey('depense-${d.id}'),
              leading: Icon(
                d.enAttente ? Icons.cloud_upload_outlined : Icons.receipt_long,
              ),
              title: Text('${d.libelle} · ${formaterFcfa(d.montant)}'),
              subtitle: Text(
                [
                  formaterDate(d.date),
                  if (d.note.isNotEmpty) d.note,
                  if (d.enAttente) "en attente d'envoi",
                ].join(' · '),
              ),
              onTap: () => _saisir(existante: d),
            ),
        ],
      ),
    );
  }
}

class _Saisie {
  const _Saisie({
    required this.categorie,
    required this.montant,
    required this.date,
    required this.note,
    this.supprimer = false,
  });

  final String categorie;
  final int montant;
  final DateTime date;
  final String note;
  final bool supprimer;
}

class _DialogueDepense extends StatefulWidget {
  const _DialogueDepense({this.existante});

  final Depense? existante;

  @override
  State<_DialogueDepense> createState() => _DialogueDepenseState();
}

class _DialogueDepenseState extends State<_DialogueDepense> {
  late String _categorie = widget.existante?.categorie ?? 'transport';
  late final _montant = TextEditingController(
    text: widget.existante == null ? '' : '${widget.existante!.montant}',
  );
  late final _note = TextEditingController(text: widget.existante?.note ?? '');
  late DateTime _date = widget.existante?.date ?? DateTime.now();

  _Saisie _saisie({bool supprimer = false}) => _Saisie(
    categorie: _categorie,
    montant: int.tryParse(_montant.text) ?? 0,
    date: _date,
    note: _note.text,
    supprimer: supprimer,
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existante == null ? 'Nouvelle dépense' : 'Modifier la dépense',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              key: const ValueKey('depense-categorie'),
              initialValue: _categorie,
              decoration: const InputDecoration(labelText: 'Catégorie'),
              items: [
                for (final e in categoriesDepense.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _categorie = v!),
            ),
            TextField(
              key: const ValueKey('depense-montant'),
              controller: _montant,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Montant',
                suffixText: 'FCFA',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Date : ${formaterDate(_date)}'),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            TextField(
              key: const ValueKey('depense-note'),
              controller: _note,
              decoration: const InputDecoration(labelText: 'Note (facultatif)'),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.existante != null)
          TextButton(
            key: const ValueKey('supprimer-depense'),
            onPressed: () async {
              if (await confirmer(
                    context,
                    titre: 'Supprimer la dépense ?',
                    message: 'La suppression reste tracée dans le journal.',
                    action: 'Supprimer',
                  ) &&
                  context.mounted) {
                Navigator.pop(context, _saisie(supprimer: true));
              }
            },
            child: const Text('Supprimer'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('enregistrer-depense'),
          onPressed: () {
            if ((int.tryParse(_montant.text) ?? 0) <= 0) {
              afficherErreurTexte(context, 'Montant invalide.');
              return;
            }
            Navigator.pop(context, _saisie());
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
