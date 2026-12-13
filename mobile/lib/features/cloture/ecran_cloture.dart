import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formats.dart';
import '../../core/widgets.dart';
import '../../data/synchro/service_synchro.dart';
import '../../domain/etat_session.dart';
import '../../domain/rapports.dart';
import '../../state/donnees.dart';
import '../../state/rapports.dart';
import '../../state/session.dart';

/// M19 — Clôture de caisse du jour (SP-53) : calcul du serveur, argent compté, écart.
///
/// Le calcul se fait sur le serveur après l'envoi de la file : il faut du réseau pour le lire.
/// La clôture elle-même passe par la file, comme toute opération.
class EcranCloture extends ConsumerStatefulWidget {
  const EcranCloture({super.key, this.maintenant});

  /// Pour les tests ; sinon l'heure du téléphone.
  final DateTime? maintenant;

  @override
  ConsumerState<EcranCloture> createState() => _EcranClotureState();
}

class _EcranClotureState extends ConsumerState<EcranCloture> {
  final _compte = TextEditingController();
  final _note = TextEditingController();
  bool _enCours = false;

  late final DateTime _jour = widget.maintenant ?? DateTime.now();
  String get _cle => jourDuTelephone(_jour);

  @override
  void initState() {
    super.initState();
    _compte.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _compte.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _montant => int.tryParse(_compte.text.replaceAll(RegExp(r'\s'), ''));

  Future<void> _cloturer(RapportCaisse rapport) async {
    final session = ref.read(sessionProvider);
    final montant = _montant;
    if (session is! MembreConnecte || montant == null) return;
    final ecart = rapport.ecart(montant);
    if (ecart != 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Écart de caisse'),
          content: Text(
            ecart > 0
                ? 'Il y a ${formaterFcfa(ecart)} de plus que prévu. Clôturer quand même ?'
                : 'Il manque ${formaterFcfa(-ecart)}. Clôturer quand même ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Recompter'),
            ),
            FilledButton(
              key: const ValueKey('confirmer-cloture'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Clôturer'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _enCours = true);
    try {
      await ref
          .read(serviceOperationsProvider)
          .cloturerCaisse(
            session.membre,
            jour: _jour,
            montantCompte: montant,
            note: _note.text,
          );
      if (!mounted) return;
      afficherErreurTexte(context, 'Clôture enregistrée.');
      _compte.clear();
      _note.clear();
      ref.invalidate(caisseProvider(_cle));
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rapport = ref.watch(caisseProvider(_cle));
    final enAttente = ref.watch(nombreEnAttenteProvider).value ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text('Clôture du ${formaterDate(_jour)}')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(caisseProvider(_cle).future),
        child: switch (rapport) {
          AsyncData(:final value) => _formulaire(context, value, enAttente),
          AsyncError(:final error) => ListView(
            children: [
              Card(
                key: const ValueKey('cloture-hors-ligne'),
                margin: const EdgeInsets.all(16),
                child: ListTile(
                  leading: const Icon(Icons.cloud_off),
                  title: Text(
                    estErreurReseau(error)
                        ? 'Connexion nécessaire : la caisse se calcule sur le serveur, '
                              'avec les ventes de tous les téléphones.'
                        : 'Lecture de la caisse impossible.',
                  ),
                  subtitle: Text(
                    enAttente > 0
                        ? '$enAttente opération(s) attendent sur ce téléphone. '
                              'Tirez vers le bas pour réessayer.'
                        : 'Tirez vers le bas pour réessayer.',
                  ),
                ),
              ),
            ],
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _formulaire(BuildContext context, RapportCaisse r, int enAttente) {
    final theme = Theme.of(context);
    final montant = _montant;
    final cloture = r.cloture;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (enAttente > 0)
          _Bandeau(
            cle: 'cloture-en-attente',
            icone: Icons.cloud_upload_outlined,
            texte:
                '$enAttente opération(s) pas encore envoyée(s) : '
                'elles ne sont pas dans ce calcul.',
          ),
        if (cloture != null)
          _Bandeau(
            cle: 'cloture-existante',
            icone: Icons.lock,
            texte:
                'Déjà clôturée par ${cloture.cloturePar} à ${formaterDateHeure(cloture.date).substring(11)} : '
                'compté ${formaterFcfa(cloture.montantCompte)}, écart ${formaterFcfa(cloture.ecart)}. '
                'Une nouvelle clôture la remplacera.',
          ),
        if (r.modifieDepuisCloture)
          const _Bandeau(
            cle: 'cloture-modifiee',
            icone: Icons.warning_amber,
            texte: 'Des opérations sont arrivées après la clôture : le solde a changé, recomptez.',
          ),
        Card(
          child: Column(
            children: [
              _Ligne(
                'Ventes en espèces (${r.ventesNombre} ventes)',
                r.ventesComptant,
              ),
              _Ligne(
                '+ Remboursements reçus en espèces',
                r.remboursementsRecus,
              ),
              _Ligne('− Dépenses du jour', r.depenses),
              const Divider(height: 1),
              ListTile(
                title: Text(
                  'Solde théorique',
                  style: theme.textTheme.titleMedium,
                ),
                trailing: Text(
                  formaterFcfa(r.soldeTheorique),
                  key: const ValueKey('solde-theorique'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            'Hors caisse : mobile money ${formaterFcfa(r.ventesMobileMoney)}, '
            'autre ${formaterFcfa(r.ventesAutre)}, crédit ${formaterFcfa(r.ventesCredit)}'
            '${r.ventesAnnulees > 0 ? ', ${r.ventesAnnulees} vente(s) annulée(s)' : ''}.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('montant-compte'),
          controller: _compte,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            labelText: 'Argent compté dans la caisse',
            suffixText: 'FCFA',
            border: OutlineInputBorder(),
          ),
        ),
        if (montant != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _Ecart(ecart: r.ecart(montant)),
          ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('note-cloture'),
          controller: _note,
          maxLength: 255,
          decoration: const InputDecoration(
            labelText: 'Note (facultatif)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        BoutonPrincipal(
          key: const ValueKey('cloturer'),
          libelle: 'Clôturer la caisse',
          enCours: _enCours,
          onPressed: montant == null ? null : () => _cloturer(r),
        ),
        const SizedBox(height: 12),
        Text(
          r.avertissement,
          style: theme.textTheme.bodySmall?.copyWith(
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.titre, this.montant);

  final String titre;
  final int montant;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(titre),
    trailing: Text(formaterFcfa(montant)),
  );
}

/// L'écart porte une icône et un mot, pas seulement une couleur.
class _Ecart extends StatelessWidget {
  const _Ecart({required this.ecart});

  final int ecart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icone, texte, couleur) = switch (ecart) {
      0 => (Icons.check_circle, 'Caisse juste', theme.colorScheme.primary),
      > 0 => (
        Icons.add_circle,
        'Excédent de ${formaterFcfa(ecart)}',
        theme.colorScheme.tertiary,
      ),
      _ => (
        Icons.remove_circle,
        'Manque ${formaterFcfa(-ecart)}',
        theme.colorScheme.error,
      ),
    };
    return Row(
      children: [
        Icon(icone, color: couleur),
        const SizedBox(width: 8),
        Text(
          texte,
          key: const ValueKey('ecart'),
          style: theme.textTheme.titleMedium,
        ),
      ],
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau({required this.cle, required this.icone, required this.texte});

  final String cle;
  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) => Card(
    key: ValueKey(cle),
    color: Theme.of(context).colorScheme.secondaryContainer,
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(leading: Icon(icone), title: Text(texte)),
  );
}
