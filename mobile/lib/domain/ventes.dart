import 'dart:convert';

import '../core/quantites.dart';
import 'panier.dart';
import 'recu.dart';

String _libelleMode(String code) => ModeReglement.values
    .firstWhere((m) => m.code == code, orElse: () => ModeReglement.autre)
    .libelle;

/// Une vente de l'historique (M10) : reçue du serveur ou encore en attente sur le téléphone.
class VenteHistorique {
  const VenteHistorique({
    required this.id,
    required this.numero,
    required this.date,
    required this.lignes,
    required this.totalBrut,
    required this.remise,
    required this.totalNet,
    required this.montantCredit,
    required this.modes,
    required this.paye,
    this.statut = 'validee',
    this.caissier,
    this.clientNom,
    this.clientId,
    this.motifAnnulation,
    this.enAttente = false,
  });

  factory VenteHistorique.fromJson(Map<String, dynamic> json) {
    final reglements = (json['reglements'] as List)
        .cast<Map<String, dynamic>>();
    return VenteHistorique(
      id: json['id'] as String,
      numero: json['numero'] as String,
      date: DateTime.parse(json['occurred_at'] as String).toLocal(),
      lignes: [
        for (final l in (json['lignes'] as List).cast<Map<String, dynamic>>())
          LigneRecu(
            produitId: l['produit'] as String?,
            libelle: l['libelle'] as String,
            quantite: lireQuantite('${l['quantite']}') ?? 0,
            prixUnitaire: l['prix_unitaire'] as int,
            total: l['total_ligne'] as int,
          ),
      ],
      totalBrut: json['total_brut'] as int,
      remise: json['remise'] as int,
      totalNet: json['total_net'] as int,
      montantCredit: json['montant_credit'] as int,
      modes: [for (final r in reglements) _libelleMode(r['mode'] as String)],
      paye: reglements.fold(0, (s, r) => s + (r['montant'] as int)),
      statut: json['statut'] as String,
      caissier: json['caissier'] as String?,
      clientNom: json['client_nom'] as String?,
      clientId: json['client'] as String?,
      motifAnnulation: (json['motif_annulation'] as String?)?.ifNotEmpty,
    );
  }

  /// Vente encore dans la file d'opérations du téléphone.
  factory VenteHistorique.depuisOperation(
    String payloadJson,
    DateTime date, {
    required Map<String, String> nomsProduits,
  }) {
    final p = jsonDecode(payloadJson) as Map<String, dynamic>;
    final lignes = [
      for (final l in (p['lignes'] as List).cast<Map<String, dynamic>>())
        () {
          final q = lireQuantite(l['quantite'] as String) ?? 0;
          final prix = l['prix_unitaire'] as int;
          return LigneRecu(
            produitId: l['produit_id'] as String,
            libelle: nomsProduits[l['produit_id']] ?? 'Produit',
            quantite: q,
            prixUnitaire: prix,
            total: totalLigne(q, prix),
          );
        }(),
    ];
    final brut = lignes.fold(0, (s, l) => s + l.total);
    final remise = (p['remise'] as int?) ?? 0;
    final reglements = (p['reglements'] as List).cast<Map<String, dynamic>>();
    return VenteHistorique(
      id: p['vente_id'] as String,
      numero: p['numero'] as String,
      date: date.toLocal(),
      lignes: lignes,
      totalBrut: brut,
      remise: remise,
      totalNet: brut - remise,
      montantCredit: (p['montant_credit'] as int?) ?? 0,
      modes: [for (final r in reglements) _libelleMode(r['mode'] as String)],
      paye: reglements.fold(0, (s, r) => s + (r['montant'] as int)),
      clientId: p['client_id'] as String?,
      enAttente: true,
    );
  }

  final String id;
  final String numero;
  final DateTime date;
  final List<LigneRecu> lignes;
  final int totalBrut;
  final int remise;
  final int totalNet;
  final int montantCredit;
  final List<String> modes;
  final int paye;

  /// `validee` ou `annulee`.
  final String statut;
  final String? caissier;
  final String? clientNom;
  final String? clientId;
  final String? motifAnnulation;
  final bool enAttente;

  bool get annulee => statut == 'annulee';

  Recu recu(String boutique) => Recu(
    boutique: boutique,
    numero: numero,
    date: date,
    lignes: lignes,
    totalBrut: totalBrut,
    remise: remise,
    totalNet: totalNet,
    paye: paye,
    modeLibelle: modes.isEmpty ? '—' : modes.join(', '),
    montantCredit: montantCredit,
    client: clientNom,
    caissier: caissier,
    annule: annulee,
  );
}

extension on String {
  String? get ifNotEmpty => isEmpty ? null : this;
}
