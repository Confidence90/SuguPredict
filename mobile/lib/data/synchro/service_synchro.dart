import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../../core/erreurs.dart';
import '../../core/quantites.dart';
import '../../domain/modeles.dart';
import '../local/base_locale.dart';
import '../remote/api_sugupredict.dart';

/// Bilan d'un envoi de la file d'opérations.
class BilanEnvoi {
  const BilanEnvoi({
    this.appliquees = 0,
    this.rejetees = 0,
    this.restantes = 0,
  });

  final int appliquees;
  final int rejetees;
  final int restantes;
}

class EnAttente {
  const EnAttente({required this.stock, required this.credit});

  final Map<String, int> stock;
  final Map<String, int> credit;
}

/// Synchronisation avec le serveur (docs/conception/04-synchronisation.md) :
/// enregistrement de l'appareil, envoi de la file d'opérations, puis réception des changements.
class ServiceSynchro {
  ServiceSynchro(this.base, this.api, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final BaseLocale base;
  final ApiSugupredict api;
  final Uuid _uuid;

  static const tailleLot = 50;

  /// Identifiant de ce téléphone, généré une fois à l'installation.
  Future<String> appareilId() async {
    final existant = await base.lireMeta('appareil_id');
    if (existant != null) return existant;
    final id = _uuid.v4();
    await base.ecrireMeta('appareil_id', id);
    return id;
  }

  /// Une base locale ne contient qu'une boutique : en changer vide le catalogue local.
  Future<void> preparer(Profil profil) async {
    final boutiqueId = profil.boutique!.id;
    if (await base.lireMeta('boutique_id') != boutiqueId) {
      await base.viderReferentiels();
      await base.ecrireMeta('boutique_id', boutiqueId);
    }
    await ajusterCompteur(profil.membre!.prefixeRecu, profil.dernierNumeroRecu);
  }

  /// Le compteur local des reçus ne repart jamais en arrière (doc 04, numérotation).
  Future<void> ajusterCompteur(String prefixe, String? dernierServeur) async {
    final serveur = int.tryParse(dernierServeur?.split('-').last ?? '') ?? 0;
    final local =
        int.tryParse(await base.lireMeta('compteur_$prefixe') ?? '') ?? 0;
    if (serveur > local) await base.ecrireMeta('compteur_$prefixe', '$serveur');
  }

  Future<void> enregistrerAppareil(String membreId) async {
    if (await base.lireMeta('appareil_membre') == membreId) return;
    await api.enregistrerAppareil(
      id: await appareilId(),
      modele: modeleAppareil,
      versionApp: versionApp,
    );
    await base.ecrireMeta('appareil_membre', membreId);
  }

  /// Envoie les opérations en attente du membre, par lots, dans l'ordre de saisie.
  /// Une erreur réseau laisse les opérations en attente : elles repartiront plus tard.
  Future<BilanEnvoi> pousser(String membreId) async {
    final appareil = await appareilId();
    var appliquees = 0, rejetees = 0;
    while (true) {
      final lot = await base.operationsEnAttente(membreId, limite: tailleLot);
      if (lot.isEmpty) break;
      await _compterTentative(lot);
      final reponse = await api.pousser(appareil, [
        for (final op in lot)
          {
            'op_id': op.opId,
            'type': op.type,
            'occurred_at': op.occurredAt.toUtc().toIso8601String(),
            'membre_id': op.membreId,
            'payload': jsonDecode(op.payload),
          },
      ]);
      await base.transaction(() async {
        for (final r
            in (reponse['resultats'] as List).cast<Map<String, dynamic>>()) {
          final statut = r['statut'] as String;
          // Un doublon est une opération déjà reçue : on reprend son statut initial.
          final etat = statut == 'doublon'
              ? (r['statut_initial'] as String? ?? 'appliquee')
              : statut;
          if (etat == 'rejetee') {
            rejetees++;
          } else {
            appliquees++;
          }
          await (base.update(
            base.operations,
          )..where((o) => o.opId.equals(r['op_id'] as String))).write(
            OperationsCompanion(
              etat: Value(etat),
              motif: Value(r['motif'] as String?),
              detail: Value(
                r['detail'] == null ? null : jsonEncode(r['detail']),
              ),
            ),
          );
        }
      });
      if (lot.length < tailleLot) break;
    }
    final restantes = (await base.operationsEnAttente(
      membreId,
      limite: 1000,
    )).length;
    return BilanEnvoi(
      appliquees: appliquees,
      rejetees: rejetees,
      restantes: restantes,
    );
  }

  Future<void> _compterTentative(List<Operation> lot) async {
    for (final op in lot) {
      await (base.update(base.operations)
            ..where((o) => o.sequence.equals(op.sequence)))
          .write(OperationsCompanion(tentatives: Value(op.tentatives + 1)));
    }
  }

  /// Reçoit les changements depuis le dernier curseur, page par page.
  Future<void> tirer() async {
    var depuis = int.tryParse(await base.lireMeta('dernier_seq') ?? '') ?? 0;
    while (true) {
      final page = await api.tirer(depuis);
      final changements = (page['changements'] as List)
          .cast<Map<String, dynamic>>();
      final seqMax = page['seq_max'] as int;
      await base.transaction(() async {
        await appliquerChangements(changements);
        await base.ecrireMeta('dernier_seq', '$seqMax');
      });
      depuis = seqMax;
      if (page['encore'] != true) break;
    }
  }

  static const _ordre = [
    'membre',
    'unite',
    'categorie',
    'fournisseur',
    'client',
    'produit',
    'stock',
  ];

  /// Applique une page de changements. Le stock reçu est celui du serveur ; on y retire les
  /// ventes encore en attente sur ce téléphone pour que l'affichage reste juste.
  Future<void> appliquerChangements(
    List<Map<String, dynamic>> changements,
  ) async {
    final tries = [...changements]
      ..sort(
        (a, b) => _ordre
            .indexOf(a['entite'] as String)
            .compareTo(_ordre.indexOf(b['entite'] as String)),
      );
    EnAttente? enAttente;
    for (final c in tries) {
      final d = c['donnees'] as Map<String, dynamic>;
      switch (c['entite']) {
        case 'unite':
          await base
              .into(base.unites)
              .insertOnConflictUpdate(
                UnitesCompanion.insert(
                  id: d['id'] as String,
                  code: d['code'] as String,
                  libelle: d['libelle'] as String,
                  decimale: Value(d['decimale'] as bool),
                  archive: Value(d['archive'] as bool),
                ),
              );
        case 'categorie':
          await base
              .into(base.categories)
              .insertOnConflictUpdate(
                CategoriesCompanion.insert(
                  id: d['id'] as String,
                  nom: d['nom'] as String,
                  ordre: Value(d['ordre'] as int),
                  archive: Value(d['archive'] as bool),
                ),
              );
        case 'produit':
          await base
              .into(base.produits)
              .insertOnConflictUpdate(
                ProduitsCompanion.insert(
                  id: d['id'] as String,
                  nom: d['nom'] as String,
                  nomRecherche: d['nom_recherche'] as String,
                  categorieId: Value(d['categorie_id'] as String?),
                  uniteId: d['unite_id'] as String,
                  codeBarres: Value(d['code_barres'] as String),
                  prixVente: d['prix_vente'] as int,
                  prixAchatMoyen: Value(d['prix_achat_moyen'] as int),
                  seuilMinimum: Value(
                    lireQuantite(d['seuil_minimum'] as String) ?? 0,
                  ),
                  archive: Value(d['archive'] as bool),
                ),
              );
        case 'stock':
          enAttente ??= await operationsEnAttenteParObjet();
          final produitId = d['produit_id'] as String;
          final serveur = lireQuantite(d['quantite'] as String) ?? 0;
          await (base.update(
            base.produits,
          )..where((p) => p.id.equals(produitId))).write(
            ProduitsCompanion(
              stock: Value(serveur + (enAttente.stock[produitId] ?? 0)),
            ),
          );
        case 'client':
          enAttente ??= await operationsEnAttenteParObjet();
          final id = d['id'] as String;
          await base
              .into(base.clients)
              .insertOnConflictUpdate(
                ClientsCompanion.insert(
                  id: id,
                  nom: d['nom'] as String,
                  telephone: Value((d['telephone'] as String?) ?? ''),
                  plafondCredit: Value(d['plafond_credit'] as int?),
                  solde: Value(
                    (d['solde_du'] as int) + (enAttente.credit[id] ?? 0),
                  ),
                  detteDepuis: Value(
                    d['dette_depuis'] == null
                        ? null
                        : DateTime.parse(d['dette_depuis'] as String),
                  ),
                  archive: Value(d['archive'] as bool),
                ),
              );
        case 'fournisseur':
          await base
              .into(base.fournisseurs)
              .insertOnConflictUpdate(
                FournisseursCompanion.insert(
                  id: d['id'] as String,
                  nom: d['nom'] as String,
                  telephone: Value((d['telephone'] as String?) ?? ''),
                  delaiLivraisonJours: Value(
                    d['delai_livraison_jours'] as int?,
                  ),
                  archive: Value(d['archive'] as bool),
                ),
              );
        case 'membre':
          await base
              .into(base.membres)
              .insertOnConflictUpdate(
                MembresCompanion.insert(
                  id: d['id'] as String,
                  nom: d['nom'] as String,
                  role: d['role'] as String,
                  prefixeRecu: d['prefixe_recu'] as String,
                  actif: Value(d['actif'] as bool),
                  pinEmpreinte: Value(d['pin_empreinte'] as String?),
                ),
              );
      }
    }
  }

  /// Effet des opérations encore en attente sur le stock (en millièmes) et sur la dette des
  /// clients : le serveur ne les connaît pas encore, le téléphone doit les garder à l'affichage.
  Future<EnAttente> operationsEnAttenteParObjet() async {
    final ops = await (base.select(
      base.operations,
    )..where((o) => o.etat.equals('en_attente'))).get();
    final stock = <String, int>{};
    final credit = <String, int>{};
    for (final op in ops) {
      final payload = jsonDecode(op.payload) as Map<String, dynamic>;
      if (op.type == 'stock.ajuster') {
        final id = payload['produit_id'] as String;
        stock[id] =
            (stock[id] ?? 0) +
            (lireQuantite(payload['quantite'] as String) ?? 0);
        continue;
      }
      if (op.type == 'remboursement.enregistrer') {
        final id = payload['client_id'] as String;
        credit[id] = (credit[id] ?? 0) - (payload['montant'] as int);
        continue;
      }
      final signe = switch (op.type) {
        'vente.enregistrer' => -1,
        'reception.enregistrer' => 1,
        _ => 0,
      };
      if (signe == 0) continue;
      for (final l
          in (payload['lignes'] as List).cast<Map<String, dynamic>>()) {
        final id = l['produit_id'] as String;
        stock[id] =
            (stock[id] ?? 0) +
            signe * (lireQuantite(l['quantite'] as String) ?? 0);
      }
      final clientId = payload['client_id'] as String?;
      final montant = (payload['montant_credit'] as int?) ?? 0;
      if (clientId != null && montant > 0) {
        credit[clientId] = (credit[clientId] ?? 0) + montant;
      }
    }
    return EnAttente(stock: stock, credit: credit);
  }

  /// Synchronisation complète : appareil, envoi, réception.
  Future<BilanEnvoi> synchroniser(Profil profil) async {
    await preparer(profil);
    final membreId = profil.membre!.id;
    await enregistrerAppareil(membreId);
    final bilan = await pousser(membreId);
    await tirer();
    await base.ecrireMeta(
      'derniere_synchro',
      DateTime.now().toUtc().toIso8601String(),
    );
    return bilan;
  }
}

/// Vrai si l'erreur vient du réseau : l'opération reste en attente sans être perdue.
bool estErreurReseau(Object e) => e is ErreurApi && e.estReseau;
