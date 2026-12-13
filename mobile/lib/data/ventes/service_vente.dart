import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/quantites.dart';
import '../../domain/modeles.dart';
import '../../domain/panier.dart';
import '../../domain/recu.dart';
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
    required this.recu,
    this.rendu = 0,
    this.motif,
  });

  final String venteId;
  final String numero;
  final int total;
  final int rendu;
  final EtatEnvoi etat;
  final String? motif;
  final Recu recu;
}

/// Ajoute une opération à la file, dans la transaction en cours.
Future<void> ajouterOperation(
  BaseLocale base, {
  required String opId,
  required String type,
  required String membreId,
  required Map<String, dynamic> payload,
  required DateTime occurredAt,
}) => base
    .into(base.operations)
    .insert(
      OperationsCompanion.insert(
        opId: opId,
        type: type,
        membreId: membreId,
        payload: jsonEncode(payload),
        occurredAt: occurredAt,
      ),
    );

/// Encaissement (SP-30 à SP-33) : la vente est d'abord écrite sur le téléphone, dans une seule
/// transaction avec la baisse du stock local, la dette du client et l'ajout à la file
/// d'opérations ; elle est ensuite envoyée tout de suite au serveur si le réseau le permet.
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
    String boutique = '',
    String? caissier,
    int? montantRecu,
    String reference = '',
    int remise = 0,
    String? remiseAutoriseePar,
    Client? client,
    int montantCredit = 0,
  }) async {
    if (panier.estVide) throw ArgumentError('Panier vide');
    final brut = panier.total;
    if (remise < 0 || remise > brut) throw ArgumentError('Remise invalide');
    final net = brut - remise;
    if (montantCredit < 0 || montantCredit > net) {
      throw ArgumentError('Crédit invalide');
    }
    if (montantCredit > 0 && client == null) {
      throw ArgumentError('Client obligatoire');
    }
    final paye = net - montantCredit;
    if (mode == ModeReglement.especes &&
        montantRecu != null &&
        montantRecu < paye) {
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
      await ajouterOperation(
        base,
        opId: opId,
        type: 'vente.enregistrer',
        membreId: membre.id,
        occurredAt: maintenant,
        payload: {
          'vente_id': venteId,
          'numero': numero,
          'client_id': client?.id,
          'lignes': [
            for (final l in panier.lignes)
              {
                'ligne_id': _uuid.v4(),
                'produit_id': l.produitId,
                'quantite': quantiteApi(l.quantite),
                'prix_unitaire': l.prixUnitaire,
              },
          ],
          'remise': remise,
          'remise_autorisee_par': ?remiseAutoriseePar,
          'reglements': [
            if (paye > 0)
              {
                'reglement_id': _uuid.v4(),
                'mode': mode.code,
                'montant': paye,
                if (reference.trim().isNotEmpty) 'reference': reference.trim(),
              },
          ],
          'montant_credit': montantCredit,
        },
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
      if (client != null && montantCredit > 0) {
        await base.customUpdate(
          'UPDATE clients SET solde = solde + ? WHERE id = ?',
          variables: [
            Variable.withInt(montantCredit),
            Variable.withString(client.id),
          ],
          updates: {base.clients},
        );
      }
      await base.ecrireMeta(cle, '$compteur');
    });

    final (etat, motif) = await envoyerEtSuivre(opId);
    return ResultatVente(
      venteId: venteId,
      numero: numero,
      total: net,
      rendu: mode == ModeReglement.especes && montantRecu != null
          ? montantRecu - paye
          : 0,
      etat: etat,
      motif: motif,
      recu: Recu(
        boutique: boutique,
        numero: numero,
        date: maintenant,
        lignes: [
          for (final l in panier.lignes)
            LigneRecu(
              libelle: l.nom,
              quantite: l.quantite,
              prixUnitaire: l.prixUnitaire,
              total: l.total,
            ),
        ],
        totalBrut: brut,
        remise: remise,
        totalNet: net,
        paye: paye,
        modeLibelle: mode.libelle,
        montantCredit: montantCredit,
        client: client?.nom,
        caissier: caissier,
      ),
    );
  }

  /// Tente l'envoi immédiat ; sans réseau, l'opération reste dans la file.
  Future<(EtatEnvoi, String?)> envoyerEtSuivre(String opId) async {
    try {
      await synchro.pousser(
        (await (base.select(
          base.operations,
        )..where((o) => o.opId.equals(opId))).getSingle()).membreId,
      );
    } catch (_) {
      // Réseau absent ou serveur indisponible : rien n'est perdu.
    }
    final op = await (base.select(
      base.operations,
    )..where((o) => o.opId.equals(opId))).getSingle();
    return switch (op.etat) {
      'appliquee' => (EtatEnvoi.appliquee, null),
      'rejetee' => (EtatEnvoi.rejetee, op.motif),
      _ => (EtatEnvoi.enAttente, null),
    };
  }
}
