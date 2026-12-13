import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/quantites.dart';
import '../../domain/modeles.dart';
import '../../domain/panier.dart';
import '../../domain/stock.dart';
import '../local/base_locale.dart';
import '../ventes/service_vente.dart';

/// Date au format AAAA-MM-JJ attendu par l'API.
String jourIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Une ligne de réception saisie par le magasinier.
class LigneSaisieReception {
  const LigneSaisieReception({
    required this.produitId,
    required this.quantite,
    required this.prixAchatUnitaire,
  });

  final String produitId;

  /// En millièmes.
  final int quantite;
  final int prixAchatUnitaire;
}

/// Autres opérations saisies sur le téléphone, toutes gardées dans la file (SP-61) :
/// clients, fournisseurs, réceptions, annulations.
class ServiceOperations {
  ServiceOperations(this.base, {Uuid? uuid, DateTime Function()? horloge})
    : _uuid = uuid ?? const Uuid(),
      _horloge = horloge ?? DateTime.now;

  final BaseLocale base;
  final Uuid _uuid;
  final DateTime Function() _horloge;

  Future<String> _enregistrer(
    Membre membre,
    String type,
    Map<String, dynamic> payload,
    Future<void> Function() local,
  ) async {
    final opId = _uuid.v4();
    await base.transaction(() async {
      await local();
      await ajouterOperation(
        base,
        opId: opId,
        type: type,
        membreId: membre.id,
        payload: payload,
        occurredAt: _horloge().toUtc(),
      );
    });
    return opId;
  }

  /// SP-33 — Nouveau client, utilisable tout de suite pour une vente à crédit.
  Future<Client> creerClient(
    Membre membre, {
    required String nom,
    String telephone = '',
    int? plafondCredit,
  }) async {
    final client = Client(
      id: _uuid.v4(),
      nom: nom.trim(),
      telephone: telephone.trim(),
      plafondCredit: plafondCredit,
      solde: 0,
      archive: false,
    );
    await _enregistrer(membre, 'client.enregistrer', {
      'id': client.id,
      'nom': client.nom,
      if (client.telephone.isNotEmpty) 'telephone': client.telephone,
      'plafond_credit': plafondCredit,
    }, () => base.into(base.clients).insert(client));
    return client;
  }

  /// SP-20 — Nouvelle catégorie, utilisable tout de suite, même hors ligne.
  Future<String> creerCategorie(Membre membre, {required String nom}) async {
    final id = _uuid.v4();
    await _enregistrer(
      membre,
      'categorie.enregistrer',
      {'id': id, 'nom': nom.trim()},
      () => base
          .into(base.categories)
          .insert(CategoriesCompanion.insert(id: id, nom: nom.trim())),
    );
    return id;
  }

  /// SP-20 — Nouvelle unité (ex. « botte »), utilisable tout de suite, même hors ligne.
  Future<String> creerUnite(
    Membre membre, {
    required String code,
    required String libelle,
    required bool decimale,
  }) async {
    final id = _uuid.v4();
    await _enregistrer(
      membre,
      'unite.enregistrer',
      {'id': id, 'code': code, 'libelle': libelle.trim(), 'decimale': decimale},
      () => base
          .into(base.unites)
          .insert(
            UnitesCompanion.insert(
              id: id,
              code: code,
              libelle: libelle.trim(),
              decimale: Value(decimale),
            ),
          ),
    );
    return id;
  }

  /// SP-21, SP-22 — Création ou modification d'un produit, même hors ligne. Le téléphone
  /// l'applique tout de suite ; le serveur garde la dernière modification reçue et note un
  /// conflit si `version_base` est dépassée. L'état d'avant est gardé (clé `_local`) pour
  /// être rétabli si le serveur refuse l'opération.
  Future<void> enregistrerProduit(
    Membre membre, {
    required String id,
    String? nom,
    String? categorieId,
    bool changerCategorie = false,
    String? uniteId,
    int? prixVente,
    int? prixAchatMoyen,
    int? seuilMinimum,
    String? codeBarres,
    int? stockInitial,
    bool? archive,
  }) async {
    final avant = await base.produit(id);
    final nouveau = avant == null;
    if (nouveau && (nom == null || uniteId == null || prixVente == null)) {
      throw ArgumentError('Nom, unité et prix obligatoires');
    }
    final payload = <String, dynamic>{
      'id': id,
      'nom': ?nom?.trim(),
      if (changerCategorie || nouveau) 'categorie': categorieId,
      'unite': ?uniteId,
      'prix_vente': ?prixVente,
      'prix_achat_moyen': ?prixAchatMoyen,
      if (seuilMinimum != null) 'seuil_minimum': quantiteApi(seuilMinimum),
      'code_barres': ?codeBarres?.trim(),
      if (nouveau && stockInitial != null && stockInitial > 0)
        'stock_initial': quantiteApi(stockInitial),
      'archive': ?archive,
      '_local': avant == null
          ? {'nouveau': true}
          : {'avant': _instantane(avant)},
    };
    await _enregistrer(membre, 'produit.enregistrer', payload, () async {
      if (nouveau) {
        await base
            .into(base.produits)
            .insert(
              ProduitsCompanion.insert(
                id: id,
                nom: nom!.trim(),
                nomRecherche: normaliserRecherche(nom),
                categorieId: Value(categorieId),
                uniteId: uniteId!,
                codeBarres: Value(codeBarres?.trim() ?? ''),
                prixVente: prixVente!,
                prixAchatMoyen: Value(prixAchatMoyen ?? 0),
                seuilMinimum: Value(seuilMinimum ?? 0),
                stock: Value(stockInitial ?? 0),
              ),
            );
        return;
      }
      await (base.update(base.produits)..where((p) => p.id.equals(id))).write(
        ProduitsCompanion(
          nom: nom == null ? const Value.absent() : Value(nom.trim()),
          nomRecherche: nom == null
              ? const Value.absent()
              : Value(normaliserRecherche(nom)),
          categorieId: changerCategorie
              ? Value(categorieId)
              : const Value.absent(),
          uniteId: Value.absentIfNull(uniteId),
          prixVente: Value.absentIfNull(prixVente),
          prixAchatMoyen: Value.absentIfNull(prixAchatMoyen),
          seuilMinimum: Value.absentIfNull(seuilMinimum),
          codeBarres: codeBarres == null
              ? const Value.absent()
              : Value(codeBarres.trim()),
          archive: Value.absentIfNull(archive),
        ),
      );
    });
  }

  Map<String, dynamic> _instantane(Produit p) => {
    'nom': p.nom,
    'categorie_id': p.categorieId,
    'unite_id': p.uniteId,
    'prix_vente': p.prixVente,
    'prix_achat_moyen': p.prixAchatMoyen,
    'seuil_minimum': p.seuilMinimum,
    'code_barres': p.codeBarres,
    'archive': p.archive,
  };

  /// SP-46 — Nouveau fournisseur.
  Future<Fournisseur> creerFournisseur(
    Membre membre, {
    required String nom,
    String telephone = '',
    int? delaiLivraisonJours,
  }) async {
    final f = Fournisseur(
      id: _uuid.v4(),
      nom: nom.trim(),
      telephone: telephone.trim(),
      delaiLivraisonJours: delaiLivraisonJours,
      archive: false,
    );
    await _enregistrer(membre, 'fournisseur.enregistrer', {
      'id': f.id,
      'nom': f.nom,
      if (f.telephone.isNotEmpty) 'telephone': f.telephone,
      'delai_livraison_jours': delaiLivraisonJours,
    }, () => base.into(base.fournisseurs).insert(f));
    return f;
  }

  /// SP-40 — Réception : le stock local monte tout de suite ; le prix d'achat moyen est
  /// recalculé par le serveur et revient au pull.
  Future<String> enregistrerReception(
    Membre membre, {
    String? fournisseurId,
    required List<LigneSaisieReception> lignes,
  }) {
    if (lignes.isEmpty) throw ArgumentError('Aucune ligne');
    return _enregistrer(
      membre,
      'reception.enregistrer',
      {
        'reception_id': _uuid.v4(),
        'fournisseur_id': fournisseurId,
        'lignes': [
          for (final l in lignes)
            {
              'ligne_id': _uuid.v4(),
              'produit_id': l.produitId,
              'quantite': quantiteApi(l.quantite),
              'prix_achat_unitaire': l.prixAchatUnitaire,
            },
        ],
      },
      () async {
        for (final l in lignes) {
          await base.customUpdate(
            'UPDATE produits SET stock = stock + ? WHERE id = ?',
            variables: [
              Variable.withInt(l.quantite),
              Variable.withString(l.produitId),
            ],
            updates: {base.produits},
          );
        }
      },
    );
  }

  /// SP-35 — Annulation par le gérant. Le stock et la dette du client sont rétablis tout de
  /// suite sur le téléphone ; le serveur fait de même à la réception. L'effet local est gardé
  /// dans l'opération (clé `_local`, jamais envoyée) pour rester juste jusqu'au pull.
  Future<String> annulerVente(
    Membre membre, {
    required String venteId,
    required String motif,
    List<({String produitId, int quantite})> lignes = const [],
    String? clientId,
    int montantCredit = 0,
  }) {
    if (motif.trim().length < 3) throw ArgumentError('Motif obligatoire');
    final credit = clientId == null ? 0 : montantCredit;
    return _enregistrer(
      membre,
      'vente.annuler',
      {
        'vente_id': venteId,
        'motif': motif.trim(),
        '_local': {
          'lignes': [
            for (final l in lignes)
              {'produit_id': l.produitId, 'quantite': quantiteApi(l.quantite)},
          ],
          'client_id': ?clientId,
          'montant_credit': credit,
        },
      },
      () async {
        for (final l in lignes) {
          await base.customUpdate(
            'UPDATE produits SET stock = stock + ? WHERE id = ?',
            variables: [
              Variable.withInt(l.quantite),
              Variable.withString(l.produitId),
            ],
            updates: {base.produits},
          );
        }
        if (clientId != null && credit > 0) {
          await base.customUpdate(
            'UPDATE clients SET solde = solde - ? WHERE id = ?',
            variables: [
              Variable.withInt(credit),
              Variable.withString(clientId),
            ],
            updates: {base.clients},
          );
        }
      },
    );
  }

  /// SP-41 — Ajustement : quantité signée (négative pour une perte), motif obligatoire.
  Future<String> ajusterStock(
    Membre membre, {
    required String produitId,
    required int quantite,
    required MotifAjustement motif,
    String note = '',
  }) {
    if (quantite == 0) throw ArgumentError('Quantité nulle');
    if (motif == MotifAjustement.autre && note.trim().length < 3) {
      throw ArgumentError('Précisez le motif');
    }
    return _enregistrer(
      membre,
      'stock.ajuster',
      {
        'ajustement_id': _uuid.v4(),
        'produit_id': produitId,
        'quantite': quantiteApi(quantite),
        'motif': motif.code,
        'note': note.trim(),
      },
      () => base.customUpdate(
        'UPDATE produits SET stock = stock + ? WHERE id = ?',
        variables: [Variable.withInt(quantite), Variable.withString(produitId)],
        updates: {base.produits},
      ),
    );
  }

  /// SP-52 — Remboursement d'un client : sa dette baisse tout de suite sur le téléphone.
  Future<String> enregistrerRemboursement(
    Membre membre, {
    required String clientId,
    required int montant,
    ModeReglement mode = ModeReglement.especes,
  }) {
    if (montant <= 0) throw ArgumentError('Montant invalide');
    return _enregistrer(
      membre,
      'remboursement.enregistrer',
      {
        'remboursement_id': _uuid.v4(),
        'client_id': clientId,
        'montant': montant,
        'mode': mode.code,
      },
      () => base.customUpdate(
        'UPDATE clients SET solde = solde - ? WHERE id = ?',
        variables: [Variable.withInt(montant), Variable.withString(clientId)],
        updates: {base.clients},
      ),
    );
  }

  /// SP-50 — Dépense nouvelle (sans [id]) ou modifiée ; `archive: true` la supprime.
  Future<String> enregistrerDepense(
    Membre membre, {
    String? id,
    String? categorie,
    int? montant,
    DateTime? date,
    String? note,
    bool? archive,
  }) {
    if (id == null && (categorie == null || montant == null || date == null)) {
      throw ArgumentError('Dépense incomplète');
    }
    if (montant != null && montant <= 0) {
      throw ArgumentError('Montant invalide');
    }
    return _enregistrer(membre, 'depense.enregistrer', {
      'id': id ?? _uuid.v4(),
      'categorie': ?categorie,
      'montant': ?montant,
      if (date != null) 'date': jourIso(date),
      'note': ?note?.trim(),
      'archive': ?archive,
    }, () async {});
  }

  /// SP-53 — Clôture de caisse du jour [jour] ; le serveur recalcule le solde théorique à la
  /// réception, et une nouvelle clôture du même jour remplace la précédente.
  Future<String> cloturerCaisse(
    Membre membre, {
    required DateTime jour,
    required int montantCompte,
    String note = '',
  }) {
    if (montantCompte < 0) throw ArgumentError('Montant invalide');
    return _enregistrer(membre, 'caisse.cloturer', {
      'jour': jourIso(jour),
      'montant_compte': montantCompte,
      'note': note.trim(),
    }, () async {});
  }

  /// SP-42 — Envoi du comptage ; le gérant peut valider dans la foulée.
  Future<void> envoyerInventaire(
    Membre membre,
    BrouillonInventaire brouillon, {
    bool valider = false,
  }) async {
    await _enregistrer(membre, 'inventaire.compter', {
      'inventaire_id': brouillon.id,
      'categories': [
        for (final c in brouillon.categories)
          if (c != 'null') c,
      ],
      'lignes': [
        for (final e in brouillon.comptes.entries)
          {'produit_id': e.key, 'quantite_comptee': quantiteApi(e.value)},
      ],
    }, () async {});
    if (valider) {
      await _enregistrer(membre, 'inventaire.valider', {
        'inventaire_id': brouillon.id,
      }, () async {});
    }
  }

  /// Nouvel identifiant d'inventaire, créé sur le téléphone.
  String nouvelIdentifiant() => _uuid.v4();
}
