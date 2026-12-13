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

  /// SP-35 — Annulation par le gérant. Le stock et la dette sont rétablis par le serveur et
  /// reviennent au pull.
  Future<String> annulerVente(
    Membre membre, {
    required String venteId,
    required String motif,
  }) {
    if (motif.trim().length < 3) throw ArgumentError('Motif obligatoire');
    return _enregistrer(membre, 'vente.annuler', {
      'vente_id': venteId,
      'motif': motif.trim(),
    }, () async {});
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
