"""Ventes et synchronisation : scénarios T1, T2, T4, T5 du plan de test (doc 04)."""

import uuid
from decimal import Decimal

import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from stock.services import quantite_recalculee
from sync.models import OperationRecue
from ventes.models import Vente

pytestmark = pytest.mark.django_db

HEURE = "2027-02-03T10:41:07Z"


def vente(membre, produits, numero=1, reglements=None, remise=0, **extra):
    """Opération vente.enregistrer : `produits` = [(produit, quantite, prix)]."""
    lignes = [
        {
            "ligne_id": str(uuid.uuid4()),
            "produit_id": str(p.pk),
            "quantite": str(q),
            "prix_unitaire": prix,
        }
        for p, q, prix in produits
    ]
    total = sum(round(Decimal(str(q)) * prix) for _, q, prix in produits) - remise
    payload = {
        "vente_id": str(uuid.uuid4()),
        "numero": f"{membre.prefixe_recu}-{numero:06d}",
        "lignes": lignes,
        "remise": remise,
        "reglements": reglements
        if reglements is not None
        else [{"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": total}],
        **extra,
    }
    return {
        "op_id": str(uuid.uuid4()),
        "type": "vente.enregistrer",
        "occurred_at": HEURE,
        "membre_id": str(membre.pk),
        "payload": payload,
    }


@pytest.fixture
def caisse(boutique_et_gerant, ajouter_membre, creer_produit, client_de, appareil_de):
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    produit = creer_produit(boutique, prix=600, stock="10")
    appareil = appareil_de(caissier)

    def pousser(*operations, membre=caissier, app=appareil):
        return client_de(membre).post(
            "/api/v1/sync/push",
            {"appareil_id": str(app.pk), "operations": list(operations)},
            format="json",
        )

    return boutique, gerant, caissier, produit, pousser


def stock(produit):
    produit.stock.refresh_from_db()
    return produit.stock.quantite


def test_vente_appliquee_stock_decremente(caisse):
    boutique, _, caissier, produit, pousser = caisse
    op = vente(caissier, [(produit, 2, 600)])
    r = pousser(op)
    assert r.status_code == 200, r.data
    res = r.data["resultats"][0]
    assert res["statut"] == "appliquee"
    assert res["resultat"]["numero"] == "C1-000001" and res["resultat"]["total_net"] == 1200
    v = Vente.objects.get(pk=op["payload"]["vente_id"])
    assert v.cree_par == caissier and v.total_net == 1200
    assert v.lignes.get().cout_unitaire == produit.prix_achat_moyen
    assert stock(produit) == Decimal("8") == quantite_recalculee(produit)
    assert r.data["seq_serveur"] > 0


def test_meme_operation_deux_fois_doublon(caisse):
    """T2 / SP-62 : un lot renvoyé après coupure ne crée aucun doublon."""
    _, _, caissier, produit, pousser = caisse
    ops = [vente(caissier, [(produit, 1, 600)], numero=n) for n in (1, 2, 3)]
    pousser(*ops[:2])
    r = pousser(*ops)
    assert [x["statut"] for x in r.data["resultats"]] == ["doublon", "doublon", "appliquee"]
    assert r.data["resultats"][0]["statut_initial"] == "appliquee"
    assert r.data["resultats"][0]["resultat"]["numero"] == "C1-000001"
    assert Vente.objects.count() == 3
    assert stock(produit) == Decimal("7")


def test_cinquante_ventes_hors_ligne(caisse, creer_produit):
    """T1 : 50 ventes poussées d'un coup."""
    boutique, _, caissier, _, pousser = caisse
    produit = creer_produit(boutique, nom="Biscuit", prix=100, stock="100")
    ops = [vente(caissier, [(produit, 1, 100)], numero=n) for n in range(1, 51)]
    r = pousser(*ops)
    assert all(x["statut"] == "appliquee" for x in r.data["resultats"])
    assert stock(produit) == Decimal("50")


def test_plus_de_cinquante_operations_refusees(caisse):
    _, _, caissier, produit, pousser = caisse
    ops = [vente(caissier, [(produit, 1, 600)], numero=n) for n in range(1, 52)]
    assert pousser(*ops).status_code == 400


def test_deux_telephones_meme_produit_stock_negatif_accepte(caisse, ajouter_membre, appareil_de):
    """T4 : deux caissiers vendent hors ligne ; le serveur cumule, le stock peut passer sous 0."""
    boutique, _, caissier, produit, pousser = caisse
    autre = ajouter_membre(boutique, Role.CAISSIER)
    pousser(vente(caissier, [(produit, 6, 600)]))
    r = pousser(vente(autre, [(produit, 6, 600)]), membre=autre, app=appareil_de(autre))
    assert r.data["resultats"][0]["statut"] == "appliquee"
    assert stock(produit) == Decimal("-2") == quantite_recalculee(produit)


def test_prix_change_pendant_hors_ligne(caisse, client_de):
    """T5 : la vente garde le prix du comptoir ; l'écart est signalé à l'audit."""
    _, gerant, caissier, produit, pousser = caisse
    client_de(gerant).patch(f"/api/v1/produits/{produit.pk}", {"prix_vente": 700}, format="json")
    r = pousser(vente(caissier, [(produit, 1, 600)]))
    assert r.data["resultats"][0]["statut"] == "appliquee"
    ligne = Vente.objects.get().lignes.get()
    assert ligne.prix_unitaire == 600 and ligne.prix_catalogue == 700
    assert JournalAudit.objects.filter(action="vente.prix_different").exists()


def test_une_operation_rejetee_n_empeche_pas_les_suivantes(caisse):
    _, _, caissier, produit, pousser = caisse
    mauvaise = vente(
        caissier,
        [(produit, 1, 600)],
        numero=1,
        reglements=[{"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": 500}],
    )
    bonne = vente(caissier, [(produit, 1, 600)], numero=2)
    r = pousser(mauvaise, bonne)
    rejet, ok = r.data["resultats"]
    assert rejet["statut"] == "rejetee" and rejet["motif"] == "donnees_invalides"
    assert "reglements" in rejet["detail"]
    assert ok["statut"] == "appliquee"
    assert stock(produit) == Decimal("9")
    trace = OperationRecue.objects.get(pk=mauvaise["op_id"])
    assert trace.statut == "rejetee" and trace.payload["numero"] == "C1-000001"
    # Renvoyée par erreur, elle revient en doublon sans être rejouée.
    r = pousser(mauvaise)
    assert r.data["resultats"][0] == {
        "op_id": uuid.UUID(mauvaise["op_id"]),
        "statut": "doublon",
        "statut_initial": "rejetee",
        "resultat": None,
    }


def test_paiement_mixte(caisse):
    _, _, caissier, produit, pousser = caisse
    op = vente(
        caissier,
        [(produit, 3, 600)],
        reglements=[
            {"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": 1000},
            {
                "reglement_id": str(uuid.uuid4()),
                "mode": "mobile_money_declare",
                "montant": 800,
                "reference": "OM 12345",
            },
        ],
    )
    assert pousser(op).data["resultats"][0]["statut"] == "appliquee"
    modes = set(Vente.objects.get().reglements.values_list("mode", flat=True))
    assert modes == {"especes", "mobile_money_declare"}


def test_vente_au_poids_arrondie_au_franc(caisse, creer_produit):
    boutique, _, caissier, _, pousser = caisse
    riz = creer_produit(boutique, nom="Riz", prix=475, stock="50", unite="kg")
    op = vente(caissier, [(riz, "1.5", 475)])  # 712,5 → 713
    assert op["payload"]["reglements"][0]["montant"] == 712  # arrondi Python au pair
    op["payload"]["reglements"][0]["montant"] = 713
    assert pousser(op).data["resultats"][0]["statut"] == "appliquee"
    assert Vente.objects.get().total_net == 713
    assert stock(riz) == Decimal("48.5")


def test_quantite_fractionnee_refusee_pour_une_piece(caisse):
    _, _, caissier, produit, pousser = caisse
    op = vente(caissier, [(produit, "0.5", 600)])
    op["payload"]["reglements"][0]["montant"] = 300
    assert pousser(op).data["resultats"][0]["motif"] == "donnees_invalides"


@pytest.mark.parametrize(
    "modif",
    [
        lambda p: p.update(numero="G1-000001"),  # préfixe d'un autre membre
        lambda p: p.update(numero="C1-12"),
        lambda p: p["lignes"][0].update(produit_id=str(uuid.uuid4())),
        lambda p: p.update(lignes=[]),
        lambda p: p.update(montant_credit=100),  # crédit : sprint 3
    ],
)
def test_ventes_invalides_rejetees(caisse, modif):
    _, _, caissier, produit, pousser = caisse
    op = vente(caissier, [(produit, 1, 600)])
    modif(op["payload"])
    res = pousser(op).data["resultats"][0]
    assert res["statut"] == "rejetee" and res["motif"] == "donnees_invalides"
    assert stock(produit) == Decimal("10")


def test_numero_deja_utilise_rejete(caisse):
    _, _, caissier, produit, pousser = caisse
    pousser(vente(caissier, [(produit, 1, 600)], numero=7))
    res = pousser(vente(caissier, [(produit, 1, 600)], numero=7)).data["resultats"][0]
    assert res["statut"] == "rejetee"
    assert Vente.objects.count() == 1


def test_produit_d_une_autre_boutique_rejete(caisse, creer_boutique, creer_produit):
    _, _, caissier, _, pousser = caisse
    autre, _ = creer_boutique("Autre")
    etranger = creer_produit(autre)
    res = pousser(vente(caissier, [(etranger, 1, 2500)])).data["resultats"][0]
    assert res["statut"] == "rejetee"
    assert stock(etranger) == Decimal("10")


def test_remise_au_dela_du_plafond(caisse, client_de):
    boutique, gerant, caissier, produit, pousser = caisse
    boutique.plafond_remise_pct = 10
    boutique.save()
    ok = pousser(vente(caissier, [(produit, 1, 600)], numero=1, remise=60))
    assert ok.data["resultats"][0]["statut"] == "appliquee"
    trop = pousser(vente(caissier, [(produit, 1, 600)], numero=2, remise=61))
    assert trop.data["resultats"][0]["motif"] == "permission_refusee"


@pytest.mark.parametrize("role", [Role.MAGASINIER, Role.COMPTABLE])
def test_roles_sans_droit_d_encaisser(caisse, ajouter_membre, appareil_de, role):
    boutique, _, _, produit, pousser = caisse
    membre = ajouter_membre(boutique, role)
    r = pousser(vente(membre, [(produit, 1, 600)]), membre=membre, app=appareil_de(membre))
    assert r.data["resultats"][0]["motif"] == "permission_refusee"


def test_operation_inconnue_rejetee(caisse):
    _, _, caissier, _, pousser = caisse
    op = {
        "op_id": str(uuid.uuid4()),
        "type": "fusee.lancer",
        "occurred_at": HEURE,
        "membre_id": str(caissier.pk),
        "payload": {},
    }
    res = pousser(op).data["resultats"][0]
    assert res["statut"] == "rejetee" and "type" in res["detail"]


def test_lot_d_un_autre_membre_refuse_en_entier(caisse, ajouter_membre):
    boutique, _, caissier, produit, pousser = caisse
    autre = ajouter_membre(boutique, Role.CAISSIER)
    r = pousser(vente(caissier, [(produit, 1, 600)]), vente(autre, [(produit, 1, 600)]))
    assert r.status_code == 400
    assert not OperationRecue.objects.exists()


def test_appareil_inconnu_revoque_ou_d_une_autre_boutique(
    caisse, creer_boutique, ajouter_membre, appareil_de, client_de
):
    _, _, caissier, produit, pousser = caisse
    op = vente(caissier, [(produit, 1, 600)])
    corps = {"appareil_id": str(uuid.uuid4()), "operations": [op]}
    r = client_de(caissier).post("/api/v1/sync/push", corps, format="json")
    assert r.status_code == 409 and r.data["code"] == "appareil_inconnu"

    autre, _ = creer_boutique("Autre")
    etranger = appareil_de(ajouter_membre(autre, Role.CAISSIER))
    assert pousser(op, app=etranger).data["code"] == "appareil_inconnu"

    revoque = appareil_de(caissier)
    revoque.revoque = True
    revoque.save()
    r = pousser(op, app=revoque)
    assert r.status_code == 403 and r.data["code"] == "appareil_revoque"
    assert not OperationRecue.objects.exists()


def test_push_met_a_jour_la_derniere_synchro(caisse):
    _, _, caissier, produit, pousser = caisse
    r = pousser(vente(caissier, [(produit, 1, 600)]))
    from comptes.models import Appareil

    assert Appareil.objects.get(membre=caissier).derniere_synchro is not None
    assert "heure_serveur" in r.data


def test_op_id_d_une_autre_boutique_ne_fuit_pas(caisse, creer_boutique, appareil_de, client_de):
    _, _, caissier, produit, pousser = caisse
    op = vente(caissier, [(produit, 1, 600)])
    pousser(op)
    autre, gerant_b = creer_boutique("Autre")
    op_b = {**op, "membre_id": str(gerant_b.pk)}
    r = client_de(gerant_b).post(
        "/api/v1/sync/push",
        {"appareil_id": str(appareil_de(gerant_b).pk), "operations": [op_b]},
        format="json",
    )
    res = r.data["resultats"][0]
    assert res["statut"] == "rejetee" and "resultat" not in res


def test_dernier_numero_recu_dans_moi(caisse, client_de):
    _, _, caissier, produit, pousser = caisse
    assert client_de(caissier).get("/api/v1/moi").data["dernier_numero_recu"] is None
    pousser(vente(caissier, [(produit, 1, 600)], numero=41))
    pousser(vente(caissier, [(produit, 1, 600)], numero=42))
    assert client_de(caissier).get("/api/v1/moi").data["dernier_numero_recu"] == "C1-000042"


# --- Pull ---------------------------------------------------------------------------------


def tirer(api, depuis=0, limite=500):
    r = api.get(f"/api/v1/sync/pull?depuis={depuis}&limite={limite}")
    assert r.status_code == 200, r.data
    return r.data


def test_premier_pull_donne_tout_le_catalogue(caisse, client_de):
    _, _, caissier, produit, _ = caisse
    d = tirer(client_de(caissier))
    entites = {}
    for c in d["changements"]:
        entites.setdefault(c["entite"], []).append(c)
    assert len(entites["unite"]) == 6
    (p,) = entites["produit"]
    assert p["id"] == str(produit.pk)
    assert p["donnees"]["prix_vente"] == 600 and p["donnees"]["nom_recherche"] == "lait nido 400 g"
    assert entites["stock"][0]["donnees"] == {"produit_id": str(produit.pk), "quantite": "10.000"}
    assert d["encore"] is False and d["seq_max"] == d["changements"][-1]["seq"]


def test_pull_incremental_et_dedoublonne(caisse, client_de):
    _, gerant, caissier, produit, pousser = caisse
    api = client_de(caissier)
    curseur = tirer(api)["seq_max"]
    assert tirer(api, curseur)["changements"] == []

    pousser(vente(caissier, [(produit, 1, 600)], numero=1))
    pousser(vente(caissier, [(produit, 2, 600)], numero=2))
    d = tirer(api, curseur)
    assert [c["entite"] for c in d["changements"]] == ["stock"]  # 2 changements, 1 envoyé
    assert d["changements"][0]["donnees"]["quantite"] == "7.000"
    assert d["seq_max"] > curseur


def test_pull_pagine(caisse, client_de):
    _, _, caissier, _, _ = caisse
    api = client_de(caissier)
    page1 = tirer(api, 0, 3)
    assert page1["encore"] is True and len(page1["changements"]) == 3
    tout = page1["changements"]
    curseur = page1["seq_max"]
    while True:
        page = tirer(api, curseur, 3)
        tout += page["changements"]
        curseur = page["seq_max"]
        if not page["encore"]:
            break
    assert len(tout) == len(tirer(api)["changements"])


def test_pull_cloisonne(caisse, creer_boutique, creer_produit, client_de):
    _, _, caissier, produit, _ = caisse
    autre, gerant_b = creer_boutique("Autre")
    creer_produit(autre, nom="Secret")
    ids = {c["id"] for c in tirer(client_de(caissier))["changements"] if c["entite"] == "produit"}
    assert ids == {str(produit.pk)}


def test_pull_parametres_invalides(caisse, client_de):
    _, _, caissier, _, _ = caisse
    api = client_de(caissier)
    assert api.get("/api/v1/sync/pull?depuis=-1").status_code == 400
    assert api.get("/api/v1/sync/pull?limite=501").status_code == 400


def test_sync_exige_un_membre(api):
    assert api.get("/api/v1/sync/pull").status_code == 401
    assert api.post("/api/v1/sync/push", {}, format="json").status_code == 401
