"""SP-65 — Fiabilité de la synchronisation.

Scénario : 2 téléphones travaillent hors ligne pendant 48 h et accumulent 200 opérations (ventes
comptant et à crédit, réceptions, ajustements, remboursements). Au retour du réseau, ils envoient
leur file par lots, dans un ordre entrelacé ; des coupures font renvoyer des lots entiers ou en
partie. Attendu : zéro perte, zéro doublon, stocks du serveur identiques au calcul attendu.
"""

import random
import uuid
from collections import Counter
from datetime import UTC, datetime, timedelta
from decimal import Decimal

import pytest

from boutiques.models import Role
from finance.models import Remboursement
from stock.models import MouvementStock, StockProduit
from stock.services import quantite_recalculee
from sync.models import OperationRecue
from tiers.models import Client
from ventes.models import Vente

pytestmark = pytest.mark.django_db

DEBUT = datetime(2026, 11, 2, 7, 0, tzinfo=UTC)


def _op(membre, type_, payload, minute):
    return {
        "op_id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": (DEBUT + timedelta(minutes=minute)).isoformat(),
        "membre_id": str(membre.pk),
        "payload": payload,
    }


class Telephone:
    """File d'attente locale d'un téléphone, et effet attendu de chaque opération sur le stock."""

    def __init__(self, membre, appareil, alea):
        self.membre, self.appareil, self.alea = membre, appareil, alea
        self.file, self.compteur = [], 0

    def vente(self, produits, minute, client=None):
        self.compteur += 1
        lignes, total, effets = [], 0, Counter()
        for produit, quantite in produits:
            lignes.append(
                {
                    "ligne_id": str(uuid.uuid4()),
                    "produit_id": str(produit.pk),
                    "quantite": str(quantite),
                    "prix_unitaire": produit.prix_vente,
                }
            )
            total += produit.prix_vente * quantite
            effets[produit.pk] -= quantite
        credit = total // 2 if client else 0
        payload = {
            "vente_id": str(uuid.uuid4()),
            "numero": f"{self.membre.prefixe_recu}-{self.compteur:06d}",
            "lignes": lignes,
            "remise": 0,
            "reglements": [
                {"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": total - credit}
            ],
            "montant_credit": credit,
            **({"client_id": str(client.pk)} if client else {}),
        }
        self.file.append((_op(self.membre, "vente.enregistrer", payload, minute), effets, credit))

    def reception(self, produit, quantite, minute):
        payload = {
            "reception_id": str(uuid.uuid4()),
            "lignes": [
                {
                    "ligne_id": str(uuid.uuid4()),
                    "produit_id": str(produit.pk),
                    "quantite": str(quantite),
                    "prix_achat_unitaire": produit.prix_vente * 7 // 10,
                }
            ],
        }
        op = _op(self.membre, "reception.enregistrer", payload, minute)
        self.file.append((op, Counter({produit.pk: quantite}), 0))

    def ajustement(self, produit, quantite, minute):
        payload = {
            "ajustement_id": str(uuid.uuid4()),
            "produit_id": str(produit.pk),
            "quantite": str(quantite),
            "motif": "casse",
            "note": "",
        }
        op = _op(self.membre, "stock.ajuster", payload, minute)
        self.file.append((op, Counter({produit.pk: quantite}), 0))

    def remboursement(self, client, montant, minute):
        payload = {
            "remboursement_id": str(uuid.uuid4()),
            "client_id": str(client.pk),
            "montant": montant,
            "mode": "especes",
        }
        op = _op(self.membre, "remboursement.enregistrer", payload, minute)
        self.file.append((op, Counter(), -montant))

    def lots(self, taille=15):
        ops = [op for op, _, _ in self.file]
        return [ops[i : i + taille] for i in range(0, len(ops), taille)]


def test_deux_telephones_200_operations_hors_ligne_48h(
    boutique_et_gerant, ajouter_membre, creer_produit, client_de, appareil_de
):
    alea = random.Random(65)
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    produits = [
        creer_produit(boutique, nom=f"Produit {i}", prix=250 * (i + 1), stock="40")
        for i in range(6)
    ]
    initial = {p.pk: Decimal("40") for p in produits}
    clients = [
        Client.objects.create(boutique=boutique, nom=f"Client {i}", plafond_credit=10**7)
        for i in range(3)
    ]

    a = Telephone(caissier, appareil_de(caissier), alea)  # comptoir
    b = Telephone(gerant, appareil_de(gerant), alea)  # gérant : ventes, réceptions, ajustements

    # 48 h hors ligne : 100 opérations par téléphone, horodatées sur deux jours.
    for i in range(100):
        minute = i * 28
        choix = alea.random()
        panier = [(p, alea.randint(1, 3)) for p in alea.sample(produits, alea.randint(1, 3))]
        if choix < 0.75:
            a.vente(panier, minute)
        elif choix < 0.9:
            a.vente(panier, minute, client=alea.choice(clients))
        else:
            a.remboursement(alea.choice(clients), 100, minute)
    for i in range(100):
        minute = i * 28 + 13
        choix = alea.random()
        if choix < 0.5:
            b.vente([(alea.choice(produits), alea.randint(1, 4))], minute)
        elif choix < 0.8:
            b.reception(alea.choice(produits), alea.randint(5, 20), minute)
        else:
            b.ajustement(alea.choice(produits), -alea.randint(1, 2), minute)
    assert len(a.file) + len(b.file) == 200

    def envoyer(tel, lot):
        r = client_de(tel.membre).post(
            "/api/v1/sync/push",
            {"appareil_id": str(tel.appareil.pk), "operations": lot},
            format="json",
        )
        assert r.status_code == 200, r.data
        return r.data["resultats"]

    # Retour du réseau : lots entrelacés entre les deux téléphones ; un lot sur trois est
    # renvoyé en entier (réponse perdue), un sur quatre en partie (coupure au milieu).
    envois = [(a, lot) for lot in a.lots()] + [(b, lot) for lot in b.lots()]
    alea.shuffle(envois)
    statuts = Counter()
    for n, (tel, lot) in enumerate(envois):
        for r in envoyer(tel, lot):
            statuts[r["statut"]] += 1
        if n % 3 == 0:
            for r in envoyer(tel, lot):
                assert r["statut"] == "doublon"
                statuts["renvoi"] += 1
        if n % 4 == 1:
            for r in envoyer(tel, lot[: len(lot) // 2] + lot[len(lot) // 2 :][:1]):
                assert r["statut"] == "doublon"

    # Zéro perte : les 200 opérations ont été appliquées une fois.
    assert statuts["appliquee"] == 200 and statuts["rejetee"] == 0
    assert OperationRecue.objects.filter(boutique=boutique).count() == 200
    assert not OperationRecue.objects.filter(boutique=boutique, statut="rejetee").exists()

    # Zéro doublon : une vente, un remboursement, un mouvement par opération.
    attendues = [op for tel in (a, b) for op, _, _ in tel.file]
    nb_ventes = sum(op["type"] == "vente.enregistrer" for op in attendues)
    assert Vente.objects.filter(boutique=boutique).count() == nb_ventes
    assert len(set(Vente.objects.filter(boutique=boutique).values_list("numero", flat=True))) == (
        nb_ventes
    )
    assert Remboursement.objects.filter(boutique=boutique).count() == sum(
        op["type"] == "remboursement.enregistrer" for op in attendues
    )

    # Stocks identiques : cache serveur = journal des mouvements = calcul fait sur les téléphones.
    attendu = Counter(initial)
    for tel in (a, b):
        for _, effets, _ in tel.file:
            attendu.update(effets)
    for p in produits:
        cache = StockProduit.objects.get(produit=p).quantite
        assert cache == quantite_recalculee(p) == attendu[p.pk], p.nom
    assert MouvementStock.objects.filter(boutique=boutique).exclude(
        type="stock_initial"
    ).count() == (
        sum(len(op["payload"].get("lignes", [None])) for op in attendues)
        - sum(op["type"] == "remboursement.enregistrer" for op in attendues)
    )

    # Dettes : Σ crédits − Σ remboursements, sans écart.
    total_dettes = sum(effet for tel in (a, b) for _, _, effet in tel.file)
    assert sum(Client.objects.filter(boutique=boutique).values_list("solde_du", flat=True)) == (
        total_dettes
    )

    # Les deux téléphones relisent le même stock au pull.
    vus = []
    for tel in (a, b):
        stock, depuis, encore = {}, 0, True
        while encore:
            r = client_de(tel.membre).get(f"/api/v1/sync/pull?depuis={depuis}&limite=100")
            assert r.status_code == 200, r.data
            for c in r.data["changements"]:
                if c["entite"] == "stock":
                    stock[c["donnees"]["produit_id"]] = Decimal(c["donnees"]["quantite"])
            depuis, encore = r.data["seq_max"], r.data["encore"]
        vus.append(stock)
    assert vus[0] == vus[1] == {str(k): v for k, v in attendu.items()}
