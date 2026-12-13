import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/quantites.dart';
import '../../core/widgets.dart';
import '../../data/local/base_locale.dart';
import '../../domain/etat_session.dart';
import '../../domain/modeles.dart';
import '../../domain/permissions.dart';
import '../../state/catalogue.dart';
import '../../state/donnees.dart';
import '../../state/session.dart';
import '../scan/scanner.dart';
import 'dialogues.dart';

/// M16 — Fiche produit : création en moins d'une minute (SP-21) ou modification (SP-22).
/// L'enregistrement marche hors ligne : le téléphone l'applique tout de suite et l'envoie
/// au serveur avec la file d'opérations.
class EcranProduit extends ConsumerStatefulWidget {
  const EcranProduit({super.key, this.produitId});

  /// Null pour un nouveau produit.
  final String? produitId;

  @override
  ConsumerState<EcranProduit> createState() => _EcranProduitState();
}

class _EcranProduitState extends ConsumerState<EcranProduit> {
  final _formulaire = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _prixVente = TextEditingController();
  final _prixAchat = TextEditingController();
  final _stockInitial = TextEditingController();
  final _seuil = TextEditingController();
  final _codeBarres = TextEditingController();
  String? _categorieId;
  String? _uniteId;
  Produit? _produit;
  bool _charge = false;
  bool _enCours = false;

  bool get _nouveau => widget.produitId == null;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final id = widget.produitId;
    if (id != null) {
      final p = await ref.read(baseLocaleProvider).produit(id);
      if (p != null) {
        _produit = p;
        _nom.text = p.nom;
        _prixVente.text = '${p.prixVente}';
        _prixAchat.text = '${p.prixAchatMoyen}';
        _seuil.text = formaterQuantite(p.seuilMinimum);
        _codeBarres.text = p.codeBarres;
        _categorieId = p.categorieId;
        _uniteId = p.uniteId;
      }
    }
    if (mounted) setState(() => _charge = true);
  }

  @override
  void dispose() {
    for (final c in [
      _nom,
      _prixVente,
      _prixAchat,
      _stockInitial,
      _seuil,
      _codeBarres,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Membre? get _membre {
    final session = ref.read(sessionProvider);
    return session is MembreConnecte ? session.membre : null;
  }

  /// SP-25 — Remplit le code-barres avec la caméra et signale un code déjà pris.
  Future<void> _scanner() async {
    final code = await ref.read(lecteurCodeBarresProvider)(context);
    if (code == null || !mounted) return;
    final existant = await ref
        .read(baseLocaleProvider)
        .produitParCodeBarres(code);
    if (!mounted) return;
    setState(() => _codeBarres.text = code);
    if (existant != null && existant.id != _produit?.id) {
      afficherErreurTexte(
        context,
        'Ce code est déjà celui de « ${existant.nom} ».',
      );
    }
  }

  Future<void> _enregistrer() async {
    if (!_formulaire.currentState!.validate()) return;
    final membre = _membre;
    if (membre == null) return;
    setState(() => _enCours = true);
    final p = _produit;
    final nom = _nom.text.trim();
    final prixVente = int.parse(_prixVente.text);
    final prixAchat = int.tryParse(_prixAchat.text) ?? 0;
    final seuil = lireQuantite(_seuil.text) ?? 0;
    final code = _codeBarres.text.trim();
    try {
      await ref
          .read(serviceOperationsProvider)
          .enregistrerProduit(
            membre,
            id: widget.produitId ?? const Uuid().v4(),
            // En modification, seuls les champs changés partent : un autre téléphone
            // peut avoir modifié le reste entre-temps.
            nom: p == null || p.nom != nom ? nom : null,
            categorieId: _categorieId,
            changerCategorie: p == null || p.categorieId != _categorieId,
            uniteId: p == null || p.uniteId != _uniteId ? _uniteId : null,
            prixVente: p == null || p.prixVente != prixVente ? prixVente : null,
            prixAchatMoyen: p == null || p.prixAchatMoyen != prixAchat
                ? prixAchat
                : null,
            seuilMinimum: p == null || p.seuilMinimum != seuil ? seuil : null,
            codeBarres: p == null || p.codeBarres != code ? code : null,
            stockInitial: _nouveau
                ? lireQuantite(_stockInitial.text.trim())
                : null,
          );
      ref.read(synchroProvider.notifier).apresOperation();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_nouveau ? 'Produit ajouté.' : 'Produit modifié.'),
        ),
      );
      context.pop();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _archiver() async {
    final ok = await confirmer(
      context,
      titre: 'Retirer ce produit ?',
      message: "Il n'apparaîtra plus à la caisse. Son historique est conservé.",
      action: 'Retirer',
    );
    final membre = _membre;
    if (!ok || membre == null) return;
    setState(() => _enCours = true);
    try {
      await ref
          .read(serviceOperationsProvider)
          .enregistrerProduit(membre, id: widget.produitId!, archive: true);
      ref.read(synchroProvider.notifier).apresOperation();
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _nouvelleCategorie() async {
    final nom = await demanderTexte(
      context,
      titre: 'Nouvelle catégorie',
      libelle: 'Nom',
    );
    final membre = _membre;
    if (nom == null || nom.trim().isEmpty || membre == null) return;
    try {
      final id = await ref
          .read(serviceOperationsProvider)
          .creerCategorie(membre, nom: nom);
      ref.read(synchroProvider.notifier).apresOperation();
      setState(() => _categorieId = id);
    } catch (e) {
      if (mounted) afficherErreur(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final peutChangerPrix =
        session is MembreConnecte && session.peut(Droit.prixModifier);
    final categories =
        ref.watch(categoriesProvider).value ?? const <Categorie>[];
    final unites = ref.watch(unitesProvider).value ?? const <Unite>[];
    if (_uniteId == null && unites.isNotEmpty) {
      _uniteId =
          (unites.where((u) => u.code == 'piece').firstOrNull ?? unites.first)
              .id;
    }
    final unite = unites.where((u) => u.id == _uniteId).firstOrNull;
    final chiffres = [FilteringTextInputFormatter.digitsOnly];

    return Scaffold(
      appBar: AppBar(
        title: Text(_nouveau ? 'Nouveau produit' : 'Modifier le produit'),
        actions: [
          if (!_nouveau)
            IconButton(
              tooltip: 'Retirer du catalogue',
              icon: const Icon(Icons.archive_outlined),
              onPressed: _enCours ? null : _archiver,
            ),
        ],
      ),
      body: !_charge
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formulaire,
              child: PageFormulaire(
                children: [
                  TextFormField(
                    key: const ValueKey('champ-nom'),
                    controller: _nom,
                    autofocus: _nouveau,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nom du produit',
                    ),
                    validator: validerObligatoire,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          key: const ValueKey('champ-categorie'),
                          initialValue: _categorieId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Catégorie',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('Aucune'),
                            ),
                            for (final c in categories)
                              DropdownMenuItem(value: c.id, child: Text(c.nom)),
                          ],
                          onChanged: (v) => setState(() => _categorieId = v),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nouvelle catégorie',
                        icon: const Icon(Icons.add),
                        onPressed: _nouvelleCategorie,
                      ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    key: ValueKey('champ-unite-$_uniteId'),
                    initialValue: _uniteId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Unité de vente',
                    ),
                    items: [
                      for (final u in unites)
                        DropdownMenuItem(value: u.id, child: Text(u.libelle)),
                    ],
                    onChanged: (v) => setState(() => _uniteId = v),
                  ),
                  TextFormField(
                    key: const ValueKey('champ-prix-vente'),
                    controller: _prixVente,
                    enabled: _nouveau || peutChangerPrix,
                    keyboardType: TextInputType.number,
                    inputFormatters: chiffres,
                    decoration: const InputDecoration(
                      labelText: 'Prix de vente',
                      suffixText: 'FCFA',
                    ),
                    validator: (v) =>
                        validerObligatoire(v, 'Indiquez le prix de vente.'),
                  ),
                  TextFormField(
                    key: const ValueKey('champ-prix-achat'),
                    controller: _prixAchat,
                    enabled: _nouveau || peutChangerPrix,
                    keyboardType: TextInputType.number,
                    inputFormatters: chiffres,
                    decoration: const InputDecoration(
                      labelText: "Prix d'achat (facultatif)",
                      suffixText: 'FCFA',
                    ),
                  ),
                  if (_nouveau)
                    TextFormField(
                      key: const ValueKey('champ-stock-initial'),
                      controller: _stockInitial,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Quantité déjà en rayon',
                        suffixText: unite?.libelle.toLowerCase(),
                      ),
                      validator: (v) => _validerQuantite(v, unite),
                    ),
                  TextFormField(
                    controller: _seuil,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: "Seuil d'alerte (facultatif)",
                      helperText: 'Le produit est signalé quand le stock descend à ce niveau.',
                    ),
                    validator: (v) => _validerQuantite(v, unite),
                  ),
                  TextFormField(
                    controller: _codeBarres,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Code-barres (facultatif)',
                      suffixIcon: IconButton(
                        key: const ValueKey('scanner-produit'),
                        tooltip: 'Scanner avec la caméra',
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: _scanner,
                      ),
                    ),
                  ),
                  if (_produit != null && !peutChangerPrix)
                    const Text('Votre rôle ne permet pas de changer les prix.'),
                  BoutonPrincipal(
                    libelle: _nouveau ? 'Ajouter le produit' : 'Enregistrer',
                    enCours: _enCours,
                    onPressed: _enregistrer,
                  ),
                ],
              ),
            ),
    );
  }

  String? _validerQuantite(String? valeur, Unite? unite) {
    if (valeur == null || valeur.trim().isEmpty) return null;
    final q = lireQuantite(valeur);
    if (q == null || q < 0) return 'Quantité invalide.';
    if (unite != null && !unite.decimale && q % millieme != 0) {
      return "L'unité « ${unite.libelle} » ne se fractionne pas.";
    }
    return null;
  }
}
