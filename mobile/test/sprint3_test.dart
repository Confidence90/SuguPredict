import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sugupredict/core/erreurs.dart';
import 'package:sugupredict/core/pin.dart';
import 'package:sugupredict/data/local/base_locale.dart';
import 'package:sugupredict/data/operations/service_operations.dart';
import 'package:sugupredict/data/remote/api_sugupredict.dart';
import 'package:sugupredict/data/synchro/service_synchro.dart';
import 'package:sugupredict/data/ventes/service_vente.dart';
import 'package:sugupredict/domain/modeles.dart';
import 'package:sugupredict/domain/panier.dart';
import 'package:sugupredict/domain/ventes.dart';
import 'package:sugupredict/features/recu/partage_recu.dart';
import 'package:sugupredict/state/donnees.dart';

import 'outils.dart';

class MockApi extends Mock implements ApiSugupredict {}

const caissier = Membre(id: 'm1', role: Role.caissier, prefixeRecu: 'C2');

void main() {
  late BaseLocale base;
  late MockApi api;
  late ServiceSynchro synchro;
  late ServiceVente ventes;
  late ServiceOperations operations;

  setUp(() async {
    base = baseMemoire();
    api = MockApi();
    when(() => api.pousser(any(), any()))
        .thenThrow(ErreurApi(ErreurApi.codeReseau, 'hors ligne'));
    synchro = ServiceSynchro(base, api);
    DateTime horloge() => DateTime.utc(2027, 2, 3, 10, 41);
    ventes = ServiceVente(base, synchro, horloge: horloge);
    operations = ServiceOperations(base, horloge: horloge);
    await base
        .into(base.produits)
        .insert(
          ProduitsCompanion.insert(
            id: 'lait',
            nom: 'Lait',
            nomRecherche: 'lait',
            uniteId: 'u',
            prixVente: 1000,
            stock: const Value(10000),
          ),
        );
  });

  tearDown(() => base.close());

  const panier = Panier([
    LignePanier(
      produitId: 'lait',
      nom: 'Lait',
      prixUnitaire: 1000,
      quantite: 3000,
      decimale: false,
    ),
  ]);

  Future<Map<String, dynamic>> derniereOperation() async =>
      jsonDecode((await base.select(base.operations).get()).last.payload)
          as Map<String, dynamic>;

  group('remise et crédit (SP-31, SP-33)', () {
    test('règles de plafond', () {
      expect(plafondRemise(3000, 10), 300);
      expect(plafondRemise(3000, 0), 0);
      expect(
        depassePlafondCredit(solde: 4000, credit: 2000, plafond: 5000),
        isTrue,
      );
      expect(
        depassePlafondCredit(solde: 3000, credit: 2000, plafond: 5000),
        isFalse,
      );
      expect(
        depassePlafondCredit(solde: 9000, credit: 2000, plafond: null),
        isFalse,
      );
    });

    test('client créé hors ligne, vente avec remise et acompte', () async {
      final client = await operations.creerClient(
        caissier,
        nom: ' Moussa ',
        telephone: '76123456',
        plafondCredit: 5000,
      );
      expect((await base.client(client.id))!.nom, 'Moussa');
      expect((await derniereOperation())['plafond_credit'], 5000);

      final r = await ventes.encaisser(
        membre: caissier,
        panier: panier,
        mode: ModeReglement.especes,
        boutique: 'Alimentation Awa',
        remise: 500,
        remiseAutoriseePar: 'g1',
        client: client,
        montantCredit: 1500,
      );
      expect(r.total, 2500);
      expect(r.etat, EtatEnvoi.enAttente);
      final p = await derniereOperation();
      expect(p['client_id'], client.id);
      expect(p['remise'], 500);
      expect(p['remise_autorisee_par'], 'g1');
      expect(p['montant_credit'], 1500);
      expect(p['reglements'].single['montant'], 1000);
      expect((await base.client(client.id))!.solde, 1500);

      final texte = r.recu.enTexte();
      expect(texte, contains('Alimentation Awa'));
      expect(texte, contains('C2-000001'));
      expect(texte, contains('Remise'));
      expect(texte, contains('À crédit (Moussa)'));
    });

    test('tout à crédit : aucun règlement', () async {
      final client = await operations.creerClient(caissier, nom: 'Awa');
      await ventes.encaisser(
        membre: caissier,
        panier: panier,
        mode: ModeReglement.especes,
        client: client,
        montantCredit: 3000,
      );
      expect((await derniereOperation())['reglements'], isEmpty);
      expect(
        (await derniereOperation()).containsKey('remise_autorisee_par'),
        isFalse,
      );
    });

    test('crédit sans client, remise trop forte : refusés', () async {
      await expectLater(
        ventes.encaisser(
          membre: caissier,
          panier: panier,
          mode: ModeReglement.especes,
          montantCredit: 1000,
        ),
        throwsArgumentError,
      );
      await expectLater(
        ventes.encaisser(
          membre: caissier,
          panier: panier,
          mode: ModeReglement.especes,
          remise: 4000,
        ),
        throwsArgumentError,
      );
      expect(await base.select(base.operations).get(), isEmpty);
    });
  });

  group('réception, fournisseur, annulation', () {
    test('réception : stock local relevé, opération complète', () async {
      final f = await operations.creerFournisseur(
        caissier,
        nom: 'Grossiste Diallo',
      );
      await operations.enregistrerReception(
        caissier,
        fournisseurId: f.id,
        lignes: const [
          LigneSaisieReception(
            produitId: 'lait',
            quantite: 12000,
            prixAchatUnitaire: 800,
          ),
        ],
      );
      expect((await base.produit('lait'))!.stock, 22000);
      final p = await derniereOperation();
      expect(p['fournisseur_id'], f.id);
      expect(p['lignes'].single['quantite'], '12.000');
      expect(p['lignes'].single['prix_achat_unitaire'], 800);
      final types = (await base.select(base.operations).get()).map(
        (o) => o.type,
      );
      expect(types, ['fournisseur.enregistrer', 'reception.enregistrer']);
    });

    test('annulation : motif obligatoire', () async {
      expect(
        () => operations.annulerVente(caissier, venteId: 'v1', motif: ' a '),
        throwsArgumentError,
      );
      await operations.annulerVente(
        caissier,
        venteId: 'v1',
        motif: 'Erreur de saisie',
      );
      expect(await base.annulationsEnAttente().first, {'v1'});
    });
  });

  group('synchronisation', () {
    test('délais de réessai croissants', () {
      expect(
        [for (var i = 1; i <= 6; i++) delaiReessai(i).inSeconds],
        [5, 30, 120, 600, 600, 600],
      );
    });

    test('le pull garde les effets des opérations en attente', () async {
      final client = await operations.creerClient(caissier, nom: 'Awa');
      await ventes.encaisser(
        membre: caissier,
        panier: panier,
        mode: ModeReglement.especes,
        client: client,
        montantCredit: 2000,
      );
      await operations.enregistrerReception(
        caissier,
        lignes: const [
          LigneSaisieReception(
            produitId: 'lait',
            quantite: 5000,
            prixAchatUnitaire: 700,
          ),
        ],
      );
      final empreinte = EmpreintePin.calculer('4826');
      await synchro.appliquerChangements([
        {
          'entite': 'stock',
          'donnees': {'produit_id': 'lait', 'quantite': '10.000'},
        },
        {
          'entite': 'client',
          'donnees': {
            'id': client.id,
            'nom': 'Awa',
            'telephone': '',
            'plafond_credit': null,
            'solde_du': 1000,
            'archive': false,
          },
        },
        {
          'entite': 'membre',
          'donnees': {
            'id': 'g1',
            'nom': 'Awa Traoré',
            'role': 'gerant',
            'prefixe_recu': 'G1',
            'actif': true,
            'pin_empreinte': empreinte,
          },
        },
      ]);
      // Serveur 10 − vente en attente 3 + réception en attente 5.
      expect((await base.produit('lait'))!.stock, 12000);
      expect((await base.client(client.id))!.solde, 1000 + 2000);
      final gerants = await base.gerantsAvecPin();
      expect(gerants.single.id, 'g1');
      expect(
        EmpreintePin.verifier('4826', gerants.single.pinEmpreinte!),
        isTrue,
      );
    });
  });

  group('historique et reçu', () {
    final json = {
      'id': 'v1',
      'numero': 'C2-000007',
      'occurred_at': '2027-02-03T10:41:00Z',
      'caissier': 'Awa Traoré',
      'client': 'c1',
      'client_nom': 'Moussa',
      'total_brut': 3000,
      'remise': 300,
      'total_net': 2700,
      'montant_credit': 700,
      'statut': 'annulee',
      'motif_annulation': 'Erreur',
      'annulee_le': '2027-02-03T11:00:00Z',
      'lignes': [
        {
          'id': 'l1',
          'produit': 'lait',
          'libelle': 'Lait',
          'quantite': '3.000',
          'prix_unitaire': 1000,
          'total_ligne': 3000,
        },
      ],
      'reglements': [
        {
          'id': 'r1',
          'mode': 'mobile_money_declare',
          'montant': 2000,
          'reference': '',
        },
      ],
    };

    test('vente lue sur le serveur', () {
      final v = VenteHistorique.fromJson(json);
      expect(v.annulee, isTrue);
      expect(v.lignes.single.quantite, 3000);
      expect(v.paye, 2000);
      expect(v.modes.single, 'Mobile money (déclaré)');
      final texte = v.recu('Alimentation Awa').enTexte();
      expect(texte, contains('VENTE ANNULÉE'));
      expect(texte, contains('Servi par Awa Traoré'));
    });

    test('vente en attente lue dans la file', () async {
      await ventes.encaisser(
        membre: caissier,
        panier: panier,
        mode: ModeReglement.especes,
      );
      final op = (await base.ventesEnAttente().first).single;
      final v = VenteHistorique.depuisOperation(
        op.payload,
        op.occurredAt,
        nomsProduits: await base.nomsProduits(),
      );
      expect(v.enAttente, isTrue);
      expect(v.numero, 'C2-000001');
      expect(v.totalNet, 3000);
      expect(v.lignes.single.libelle, 'Lait');
    });

    test('reçu PDF généré sans police embarquée', () async {
      final octets = await recuPdf(
        VenteHistorique.fromJson(json).recu('Boutique — Bamako'),
      );
      expect(String.fromCharCodes(octets.take(5)), '%PDF-');
    });
  });
}
