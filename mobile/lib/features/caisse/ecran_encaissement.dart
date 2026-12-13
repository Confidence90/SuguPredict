import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routeur.dart';
import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../data/ventes/service_vente.dart';
import '../../domain/etat_session.dart';
import '../../domain/panier.dart';
import '../../domain/permissions.dart';
import '../../state/donnees.dart';
import '../../state/panier.dart';
import '../../state/session.dart';
import 'dialogues_caisse.dart';

/// M08 — Encaissement : espèces avec monnaie à rendre, mobile money déclaré, autre (SP-32),
/// remise (SP-31) et vente à crédit (SP-33).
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
  final _acompte = TextEditingController();
  bool _enCours = false;
  int _remise = 0;
  String? _remiseAutoriseePar;
  bool _credit = false;
  Client? _client;

  @override
  void dispose() {
    _recu.dispose();
    _reference.dispose();
    _acompte.dispose();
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

  /// Ce que le client paie tout de suite ; le reste va sur son compte quand la vente est à crédit.
  int _payeMaintenant(int net) =>
      _credit ? (int.tryParse(_acompte.text) ?? 0).clamp(0, net) : net;

  Future<void> _choisirRemise(MembreConnecte session, int brut) async {
    final remise = await demanderRemise(
      context,
      totalBrut: brut,
      initiale: _remise,
    );
    if (remise == null || !mounted) return;
    final plafond = plafondRemise(brut, session.boutique.plafondRemisePct);
    String? autorisePar;
    if (remise > plafond && !session.peut(Droit.ventesRemiseHorsPlafond)) {
      final gerants = await ref.read(baseLocaleProvider).gerantsAvecPin();
      if (!mounted) return;
      if (gerants.isEmpty) {
        afficherErreurTexte(
          context,
          'Remise limitée à ${formaterFcfa(plafond)}. Aucun gérant n\'a de PIN sur ce '
          'téléphone : synchronisez, ou demandez au gérant de définir son PIN.',
        );
        return;
      }
      final gerant = await autorisationGerant(context, gerants);
      if (gerant == null) return;
      autorisePar = gerant.id;
    }
    setState(() {
      _remise = remise;
      _remiseAutoriseePar = autorisePar;
    });
  }

  Future<void> _valider(int brut) async {
    final session = ref.read(sessionProvider);
    if (session is! MembreConnecte) return;
    final net = brut - _remise;
    final paye = _payeMaintenant(net);
    final recu = _montantRecu;
    if (_credit && _client == null) {
      afficherErreurTexte(context, 'Choisissez le client qui prend à crédit.');
      return;
    }
    if (_mode == ModeReglement.especes && recu != null && recu < paye) {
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
            boutique: session.boutique.nom,
            caissier: session.utilisateur.nomComplet,
            montantRecu: _mode == ModeReglement.especes ? recu : null,
            reference: _reference.text,
            remise: _remise,
            remiseAutoriseePar: _remiseAutoriseePar,
            client: _credit ? _client : null,
            montantCredit: net - paye,
          );
      ref.read(panierProvider.notifier).vider();
      if (resultat.etat == EtatEnvoi.enAttente) {
        ref.read(synchroProvider.notifier).apresOperation();
      }
      if (mounted) context.go(Routes.venteTerminee, extra: resultat);
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brut = ref.watch(panierProvider).total;
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final net = brut - _remise;
    final total = _payeMaintenant(net);
    final aCredit = net - total;
    final recu = _montantRecu;
    final rendu = recu == null ? null : recu - total;
    final client = _client;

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
          if (_remise > 0 || aCredit > 0)
            Text(
              [
                if (_remise > 0)
                  'Total ${formaterFcfa(brut)} − remise ${formaterFcfa(_remise)}',
                if (aCredit > 0) 'À crédit : ${formaterFcfa(aCredit)}',
              ].join('\n'),
              key: const ValueKey('detail-total'),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          if (session is MembreConnecte && session.peut(Droit.ventesRemise))
            ListTile(
              key: const ValueKey('bouton-remise'),
              leading: const Icon(Icons.percent),
              title: Text(
                _remise > 0
                    ? 'Remise : ${formaterFcfa(_remise)}'
                    : 'Accorder une remise',
              ),
              subtitle: _remiseAutoriseePar != null
                  ? const Text('Autorisée par le gérant')
                  : null,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _choisirRemise(session, brut),
            ),
          if (session is MembreConnecte &&
              session.peut(Droit.ventesCredit)) ...[
            SwitchListTile(
              key: const ValueKey('switch-credit'),
              secondary: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Vente à crédit'),
              value: _credit,
              onChanged: (v) => setState(() => _credit = v),
            ),
            if (_credit) ...[
              ListTile(
                key: const ValueKey('choisir-client'),
                leading: const Icon(Icons.person),
                title: Text(client?.nom ?? 'Choisir le client'),
                subtitle: client == null
                    ? null
                    : Text('Doit déjà ${formaterFcfa(client.solde)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final c = await choisirClient(context);
                  if (c != null) setState(() => _client = c);
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  key: const ValueKey('acompte'),
                  controller: _acompte,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Payé maintenant (0 si tout à crédit)',
                    suffixText: 'FCFA',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (client != null &&
                  depassePlafondCredit(
                    solde: client.solde,
                    credit: aCredit,
                    plafond: client.plafondCredit,
                  ))
                Card(
                  key: const ValueKey('alerte-plafond'),
                  color: theme.colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(
                      'Plafond de ${formaterFcfa(client.plafondCredit!)} dépassé : '
                      'la dette passera à ${formaterFcfa(client.solde + aCredit)}.',
                    ),
                  ),
                ),
            ],
          ],
          if (total > 0)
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
          if (total == 0)
            const SizedBox.shrink()
          else if (_mode == ModeReglement.especes) ...[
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
            onPressed: () => _valider(brut),
          ),
        ),
      ),
    );
  }
}
