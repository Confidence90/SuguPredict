import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/quantites.dart';
import '../../domain/modeles.dart';
import '../../domain/panier.dart';
import '../local/base_locale.dart';
import '../synchro/service_synchro.dart';

enum EtatEnvoi {
  /// Reçue et appliquée par le serveur.
  appliquee,

  /// Enregistrée sur le téléphone ; elle partira au retour du réseau.
  enAttente,

  /// Refusée par le serveur : le gérant la verra dans « Opérations à vérifier ».
  rejetee,
}

class ResultatVente {
  const ResultatVente({
    required this.venteId,
    required this.numero,
    required this.total,
    required this.etat,
    this.rendu = 0,
    this.motif,
  });

  final String venteId;
  final String numero;
  final int total;
  final int rendu;
  final EtatEnvoi etat;
  final String? motif;
}

/// Encaissement (SP-30, SP-32) : la vente est d'abord écrite sur le téléphone, dans une seule
/// transaction avec la baisse du stock local et l'ajout à la file d'opérations ; elle est
/// ensuite envoyée tout de suite au serveur si le réseau le permet.
class ServiceVente {
  ServiceVente(
    this.base,
    this.synchro, {
    Uuid? uuid,
    DateTime Function()? horloge,
  }) : _uuid = uuid ?? const Uuid(),
       _horloge = horloge ?? DateTime.now;

  final BaseLocale base;
  final ServiceSynchro synchro;
  final Uuid _uuid;
  final DateTime Function() _horloge;

  Future<ResultatVente> encaisser({
    required Membre membre,
    required Panier panier,
    required ModeReglement mode,
    int? montantRecu,
    String reference = '',
  }) async {
    if (panier.estVide) throw ArgumentError('Panier vide');
    final total = panier.total;
    if (mode == ModeReglement.especes &&
        montantRecu != null &&
        montantRecu < total) {
      throw ArgumentError('Montant reçu insuffisant');
    }
    final venteId = _uuid.v4();
    final opId = _uuid.v4();
    final maintenant = _horloge().toUtc();
    late final String numero;

    await base.transaction(() async {
      final cle = 'compteur_${membre.prefixeRecu}';
      final compteur = (int.tryParse(await base.lireMeta(cle) ?? '') ?? 0) + 1;
      numero = '${membre.prefixeRecu}-${compteur.toString().padLeft(6, '0')}';
      final payload = {
        'vente_id': venteId,
        'numero': numero,
        'client_id': null,
        'lignes': [
          for (final l in panier.lignes)
            {
              'ligne_id': _uuid.v4(),
              'produit_id': l.produitId,
              'quantite': quantiteApi(l.quantite),
              'prix_unitaire': l.prixUnitaire,
            },
        ],
        'remise': 0,
        'reglements': [
          {
            'reglement_id': _uuid.v4(),
            'mode': mode.code,
            'montant': total,
            if (reference.trim().isNotEmpty) 'reference': reference.trim(),
          },
        ],
        'montant_credit': 0,
      };
      await base
          .into(base.operations)
          .insert(
            OperationsCompanion.insert(
              opId: opId,
              type: 'vente.enregistrer',
              membreId: membre.id,
              payload: jsonEncode(payload),
              occurredAt: maintenant,
            ),
          );
      for (final l in panier.lignes) {
        await base.customUpdate(
          'UPDATE produits SET stock = stock - ? WHERE id = ?',
          variables: [
            Variable.withInt(l.quantite),
            Variable.withString(l.produitId),
          ],
          updates: {base.produits},
        );
      }
      await base.ecrireMeta(cle, '$compteur');
    });

    var etat = EtatEnvoi.enAttente;
    String? motif;
    try {
      await synchro.pousser(membre.id);
      final op = await (base.select(
        base.operations,
      )..where((o) => o.opId.equals(opId))).getSingle();
      if (op.etat == 'appliquee') etat = EtatEnvoi.appliquee;
      if (op.etat == 'rejetee') {
        etat = EtatEnvoi.rejetee;
        motif = op.motif;
      }
    } catch (e) {
      // Réseau absent ou serveur indisponible : la vente reste dans la file, rien n'est perdu.
    }
    return ResultatVente(
      venteId: venteId,
      numero: numero,
      total: total,
      rendu: mode == ModeReglement.especes && montantRecu != null
          ? montantRecu - total
          : 0,
      etat: etat,
      motif: motif,
    );
  }
}
