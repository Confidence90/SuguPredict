import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../domain/etat_session.dart';
import '../../domain/panier.dart';
import '../../state/donnees.dart';
import '../../state/panier.dart';
import '../../state/session.dart';

/// M08 — Encaissement : espèces avec monnaie à rendre, mobile money déclaré, autre (SP-32).
/// L'application ne vérifie aucun paiement : le mode est seulement déclaré par le caissier.
class EcranEncaissement extends ConsumerStatefulWidget {
  const EcranEncaissement({super.key});

  @override
  ConsumerState<EcranEncaissement> createState() => _EcranEncaissementState();
}

class _EcranEncaissementState extends ConsumerState<EcranEncaissement> {
  ModeReglement _mode = ModeReglement.especes;
  final _recu = TextEditingController();
  final _reference = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _recu.dispose();
    _reference.dispose();
    super.dispose();
  }

  int? get _montantRecu => int.tryParse(_recu.text);

  /// Billets proposés : le montant exact puis les sommes rondes au-dessus.
  static List<int> suggestions(int total) {
    final s = <int>{total};
    for (final pas in [500, 1000, 2000, 5000, 10000]) {
      final arrondi = ((total + pas - 1) ~/ pas) * pas;
      if (arrondi > total) s.add(arrondi);
    }
    return (s.toList()..sort()).take(4).toList();
  }

  Future<void> _valider(int total) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final recu = _montantRecu;
    if (_mode == ModeReglement.especes && recu != null && recu < total) {
      afficherErreurTexte(context, 'Le montant reçu est inférieur au total.');
      return;
    }
    setState(() => _enCours = true);
    try {
      final resultat = await ref
          .read(serviceVenteProvider)
          .encaisser(
            membre: session.membre,
            panier: ref.read(panierProvider),
            mode: _mode,
            montantRecu: _mode == ModeReglement.especes ? recu : null,
            reference: _reference.text,
          );
      ref.read(panierProvider.notifier).vider();
      if (mounted) context.go(Routes.venteTerminee, extra: resultat);
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = ref.watch(panierProvider).total;
    final theme = Theme.of(context);
    final recu = _montantRecu;
    final rendu = recu == null ? null : recu - total;

    return Scaffold(
      appBar: AppBar(title: const Text('Encaissement')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'À payer',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            formaterFcfa(total),
            key: const ValueKey('a-payer'),
            style: theme.textTheme.displaySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          RadioGroup<ModeReglement>(
            groupValue: _mode,
            onChanged: (v) => setState(() => _mode = v!),
            child: Column(
              children: [
                for (final m in ModeReglement.values)
                  RadioListTile<ModeReglement>(
                    key: ValueKey('mode-${m.code}'),
                    value: m,
                    title: Text(m.libelle),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_mode == ModeReglement.especes) ...[
            TextField(
              key: const ValueKey('montant-recu'),
              controller: _recu,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Montant reçu (facultatif)',
                suffixText: 'FCFA',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in suggestions(total))
                  ActionChip(
                    label: Text(formaterFcfa(s)),
                    onPressed: () => setState(() => _recu.text = '$s'),
                  ),
              ],
            ),
            if (rendu != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  rendu >= 0
                      ? 'À rendre : ${formaterFcfa(rendu)}'
                      : 'Il manque ${formaterFcfa(-rendu)}',
                  key: const ValueKey('a-rendre'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: rendu >= 0 ? null : theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
          ] else ...[
            TextField(
              controller: _reference,
              decoration: const InputDecoration(
                labelText: 'Référence (facultatif)',
                helperText: 'Ex. numéro de transaction donné par le client.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: theme.colorScheme.secondaryContainer,
              child: const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text(
                  "Paiement déclaré : SuguPredict ne vérifie pas que l'argent est arrivé. "
                  'Contrôlez-le sur votre téléphone avant de valider.',
                ),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: BoutonPrincipal(
            key: const ValueKey('valider-vente'),
            libelle: 'Valider la vente',
            enCours: _enCours,
            onPressed: () => _valider(total),
          ),
        ),
      ),
    );
  }
}
