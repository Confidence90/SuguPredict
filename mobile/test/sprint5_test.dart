import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/operations/service_operations.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/rapports.dart';
import 'package:sugupredict/features/rapports/graphique_jours.dart';

import 'outils.dart';

const gerant = Membre(id: 'm1', role: Role.gerant, prefixeRecu: 'G1');

/// Réponse de GET /rapports/tableau-de-bord, telle que l'écrit le serveur.
Map<String, dynamic> tableauJson() => {
  'jour': '2026-12-13',
  'aujourd_hui': {
    'ventes_nombre': 4,
    'ventes_total': 5700,
    'remises': 0,
    'ventes_credit': 2000,
    'panier_moyen': 1425,
    'marge_brute': 1900,
    'depenses': 700,
    'benefice_estime': 1200,
  },
  'hier': {'ventes_nombre': 3, 'ventes_total': 3800, 'benefice_estime': 900},
  'sept_jours': [
    for (var i = 7; i <= 13; i++)
      {
        'periode': '2026-12-${i.toString().padLeft(2, '0')}',
        'nombre': i == 13 ? 4 : 0,
        'total': i == 13 ? 5700 : 0,
        'remises': 0,
      },
  ],
  'top_produits': [
    {
      'produit': 'p1',
      'nom': 'Lait',
      'unite': 'piece',
      'quantite': '7.000',
      'montant': 4200,
    },
  ],
  'stock': {
    'sous_seuil': 1,
    'alertes': [
      {
        'produit': 'p1',
        'nom': 'Lait',
        'unite': 'piece',
        'quantite': '3.000',
        'seuil_minimum': '12.000',
      },
    ],
    'valeur_totale': 18000,
  },
  'dettes': {'total': 1500, 'debiteurs': 1},
  'caisse': {'solde_theorique': 2900, 'cloturee': true, 'ecart': -100},
  'avertissement': 'Estimation de gestion, pas une comptabilité certifiée.',
};

Map<String, dynamic> caisseJson({Map<String, dynamic>? cloture}) => {
  'jour': '2026-12-13',
  'ventes_nombre': 4,
  'ventes_total': 5700,
  'ventes_annulees': 1,
  'ventes_comptant': 3100,
  'ventes_mobile_money': 600,
  'ventes_autre': 0,
  'ventes_credit': 2000,
  'remboursements_recus': 500,
  'remboursements_autres': 0,
  'depenses': 700,
  'solde_theorique': 2900,
  'cloture': cloture,
  'modifie_depuis_cloture': false,
  'avertissement': 'Estimation de gestion, pas une comptabilité certifiée.',
};

void main() {
  group('tableau de bord (SP-70)', () {
    test('lecture de la réponse du serveur', () {
      final t = TableauDeBord.fromJson(tableauJson());
      expect(t.aujourdhui.ventesTotal, 5700);
      expect(t.aujourdhui.beneficeEstime, 1200);
      expect(t.hier.ventesTotal, 3800);
      expect(t.septJours, hasLength(7));
      expect(t.septJours.last.jour, DateTime(2026, 12, 13));
      expect(t.topProduits.single.quantite, 7000);
      expect(t.alertes.single.seuil, 12000);
      expect((t.dettesTotal, t.debiteurs), (1500, 1));
      expect((t.caisseCloturee, t.ecartCaisse), (true, -100));
    });

    test('variation par rapport à la veille', () {
      expect(variationPourcent(5700, 3800), 50);
      expect(variationPourcent(1900, 3800), -50);
      expect(variationPourcent(100, 0), isNull);
    });

    test('jours de la semaine en français', () {
      expect(jourSemaine(DateTime(2026, 12, 13)), 'dimanche');
      expect(jourSemaine(DateTime(2026, 12, 14), court: true), 'lun');
    });
  });

  group('caisse (SP-53)', () {
    test('calcul, écart et clôture existante', () {
      final r = RapportCaisse.fromJson(
        caisseJson(
          cloture: {
            'montant_compte': 2800,
            'solde_theorique': 2900,
            'ecart': -100,
            'cloturee_par': 'Awa',
            'occurred_at': '2026-12-13T19:02:00Z',
            'version': 1,
          },
        ),
      );
      expect(r.soldeTheorique, 2900);
      expect(r.ecart(2900), 0);
      expect(r.ecart(3000), 100);
      expect(r.ecart(2500), -400);
      expect(r.cloture!.ecart, -100);
      expect(r.cloture!.cloturePar, 'Awa');
    });

    test('la clôture part dans la file avec le jour et le montant', () async {
      final base = baseMemoire();
      addTearDown(base.close);
      final ops = ServiceOperations(
        base,
        horloge: () => DateTime.utc(2026, 12, 13, 19, 5),
      );
      await ops.cloturerCaisse(
        gerant,
        jour: DateTime(2026, 12, 13),
        montantCompte: 2800,
        note: '  Billet abîmé ',
      );
      final op = (await base.select(base.operations).get()).single;
      expect(op.type, 'caisse.cloturer');
      expect(jsonDecode(op.payload), {
        'jour': '2026-12-13',
        'montant_compte': 2800,
        'note': 'Billet abîmé',
      });
      expect(
        () => ops.cloturerCaisse(
          gerant,
          jour: DateTime(2026, 12, 13),
          montantCompte: -1,
        ),
        throwsArgumentError,
      );
    });
  });

  group('premiers pas (SP-101)', () {
    test('étapes calculées depuis la base locale', () async {
      final base = baseMemoire();
      addTearDown(base.close);
      var pas = await base.premiersPas().first;
      expect(pas.faits, 1);
      expect(pas.termine, isFalse);

      await base
          .into(base.membres)
          .insert(
            MembresCompanion.insert(
              id: 'g',
              nom: 'Awa',
              role: 'gerant',
              prefixeRecu: 'G1',
            ),
          );
      await base
          .into(base.membres)
          .insert(
            MembresCompanion.insert(
              id: 'c',
              nom: 'Moussa',
              role: 'caissier',
              prefixeRecu: 'C1',
            ),
          );
      await base
          .into(base.unites)
          .insert(UnitesCompanion.insert(id: 'u', code: 'piece', libelle: 'P'));
      for (var i = 0; i < 5; i++) {
        await base
            .into(base.produits)
            .insert(
              ProduitsCompanion.insert(
                id: 'p$i',
                nom: 'P$i',
                nomRecherche: 'p$i',
                uniteId: 'u',
                prixVente: 100,
                archive: Value(i == 4),
              ),
            );
      }
      pas = await base.premiersPas().first;
      expect(
        (pas.employeAjoute, pas.produits, pas.produitsAjoutes),
        (true, 4, false),
      );
      expect(pas.faits, 2);

      await (base.update(base.produits)..where((p) => p.id.equals('p4'))).write(
        const ProduitsCompanion(archive: Value(false)),
      );
      await ServiceOperations(base).enregistrerDepense(
        gerant,
        categorie: 'transport',
        montant: 100,
        date: DateTime(2026, 12, 13),
      );
      expect((await base.premiersPas().first).venteFaite, isFalse);
      await base
          .into(base.operations)
          .insert(
            OperationsCompanion.insert(
              opId: 'v1',
              type: 'vente.enregistrer',
              membreId: 'g',
              payload: '{}',
              occurredAt: DateTime.utc(2026, 12, 13),
            ),
          );
      pas = await base.premiersPas().first;
      expect(pas.termine, isTrue);
    });
  });

  group('aide (SP-102)', () {
    test('lien WhatsApp avec l\'identifiant de la boutique', () {
      final lien = lienSupport(
        '+223 70 00 00 00',
        boutiqueId: 'b1',
        boutiqueNom: 'Alimentation Awa',
      )!;
      expect(lien.host, 'wa.me');
      expect(lien.path, '/22370000000');
      expect(lien.queryParameters['text'], contains('Identifiant : b1'));
      expect(lienSupport('', boutiqueId: 'b1', boutiqueNom: 'x'), isNull);
    });
  });
}
