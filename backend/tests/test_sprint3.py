"""Sprint 3 : clients, fournisseurs, crédit, remise autorisée, annulation, réceptions."""

import uuid
from decimal import Decimal

import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from boutiques.pin import empreinte_pin
from stock.models import Reception
from stock.receptions import nouveau_prix_moyen
from stock.services import quantite_recalculee
from tests.test_sync import HEURE, stock, tirer, vente
from tiers.models import Client, Fournisseur
from ventes.models import Vente

pytestmark = pytest.mark.django_db


def op(membre, type_, payload):
    return {
        "op_id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": HEURE,
        "membre_id": str(membre.pk),
        "payload": payload,
    }


@pytest.fixture
def boutique3(boutique_et_gerant, ajouter_membre, creer_produit, client_de, appareil_de):
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    magasinier = ajouter_membre(boutique, Role.MAGASINIER)
    produit = creer_produit(boutique, prix=600, stock="10")
    produit.prix_achat_moyen = 400
    produit.save()
    appareils = {}

    def pousser(*operations, membre=caissier):
        if membre.pk not in appareils:
            appareils[membre.pk] = appareil_de(membre)
        r = client_de(membre).post(
            "/api/v1/sync/push",
            {"appareil_id": str(appareils[membre.pk].pk), "operations": list(operations)},
            format="json",
        )
        assert r.status_code == 200, r.data
        return r.data["resultats"]

    return boutique, gerant, caissier, magasinier, produit, pousser


# --- Clients et fournisseurs ---------------------------------------------------------------


def test_clients_par_l_api(boutique3, client_de):
    _, gerant, caissier, magasinier, _, _ = boutique3
    r = client_de(caissier).post(
        "/api/v1/clients",
        {"nom": "Mariam", "telephone": "76 11 22 33", "plafond_credit": 20000},
        format="json",
    )
    assert r.status_code == 201, r.data
    assert r.data["telephone"] == "+22376112233" and r.data["solde_du"] == 0
    assert client_de(magasinier).get("/api/v1/clients").status_code == 403


def test_fournisseurs_par_l_api(boutique3, client_de):
    _, _, caissier, magasinier, _, _ = boutique3
    r = client_de(magasinier).post(
        "/api/v1/fournisseurs",
        {"nom": "Grossiste Sylla", "delai_livraison_jours": 3},
        format="json",
    )
    assert r.status_code == 201
    assert client_de(caissier).get("/api/v1/fournisseurs").status_code == 403


def test_client_cree_hors_ligne_puis_modifie_avec_conflit(boutique3):
    _, _, caissier, _, _, pousser = boutique3
    cid = str(uuid.uuid4())
    (r,) = pousser(op(caissier, "client.enregistrer", {"id": cid, "nom": "Awa"}))
    assert r["statut"] == "appliquee" and r["resultat"]["version"] == 1
    (r,) = pousser(op(caissier, "client.enregistrer", {"id": cid, "telephone": "76000001"}))
    assert r["resultat"]["version"] == 2
    (r,) = pousser(
        op(caissier, "client.enregistrer", {"id": cid, "nom": "Awa T.", "version_base": 1})
    )
    assert r["statut"] == "appliquee"
    client = Client.objects.get(pk=cid)
    assert client.nom == "Awa T." and client.telephone == "+22376000001" and client.version == 3
    assert JournalAudit.objects.filter(action="sync.conflit").exists()


def test_magasinier_ne_cree_pas_de_client(boutique3):
    _, _, _, magasinier, _, pousser = boutique3
    (r,) = pousser(
        op(magasinier, "client.enregistrer", {"id": str(uuid.uuid4()), "nom": "X"}),
        membre=magasinier,
    )
    assert r["motif"] == "permission_refusee"


# --- Vente à crédit (SP-33) ----------------------------------------------------------------


def test_vente_a_credit_cree_la_dette(boutique3):
    _, _, caissier, _, produit, pousser = boutique3
    cid = str(uuid.uuid4())
    o = vente(
        caissier,
        [(produit, 3, 600)],
        reglements=[{"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": 500}],
        client_id=cid,
        montant_credit=1300,
    )
    resultats = pousser(op(caissier, "client.enregistrer", {"id": cid, "nom": "Awa"}), o)
    assert [x["statut"] for x in resultats] == ["appliquee", "appliquee"]
    client = Client.objects.get(pk=cid)
    assert client.solde_du == 1300
    assert Vente.objects.get().client_id == client.pk


def test_credit_sans_client_refuse(boutique3):
    _, _, caissier, _, produit, pousser = boutique3
    o = vente(caissier, [(produit, 1, 600)], reglements=[], montant_credit=600)
    (r,) = pousser(o)
    assert r["statut"] == "rejetee" and "client_id" in r["detail"]


def test_plafond_de_credit_depasse_accepte_et_signale(boutique3):
    boutique, _, caissier, _, produit, pousser = boutique3
    client = Client.objects.create(boutique=boutique, nom="Moussa", plafond_credit=1000)
    o = vente(
        caissier, [(produit, 2, 600)], reglements=[], client_id=str(client.pk), montant_credit=1200
    )
    (r,) = pousser(o)
    assert r["statut"] == "appliquee"
    client.refresh_from_db()
    assert client.solde_du == 1200
    assert JournalAudit.objects.filter(action="client.plafond_depasse").exists()


# --- Remise (SP-31) ------------------------------------------------------------------------


def test_remise_hors_plafond_autorisee_par_le_gerant(boutique3):
    boutique, gerant, caissier, _, produit, pousser = boutique3
    boutique.plafond_remise_pct = 5
    boutique.save()
    sans = vente(caissier, [(produit, 1, 600)], numero=1, remise=100)
    avec = vente(
        caissier, [(produit, 1, 600)], numero=2, remise=100, remise_autorisee_par=str(gerant.pk)
    )
    par_caissier = vente(
        caissier, [(produit, 1, 600)], numero=3, remise=100, remise_autorisee_par=str(caissier.pk)
    )
    r1, r2, r3 = pousser(sans, avec, par_caissier)
    assert r1["motif"] == "permission_refusee"
    assert r2["statut"] == "appliquee"
    assert r3["motif"] == "permission_refusee"
    v = Vente.objects.get()
    assert v.remise == 100 and v.total_net == 500 and v.remise_autorisee_par == gerant
    entree = JournalAudit.objects.get(action="vente.remise_hors_plafond")
    assert entree.apres["autorisee_par"] == str(gerant.pk)


def test_gerant_desactive_n_autorise_plus(boutique3, client_de):
    boutique, gerant, caissier, _, produit, pousser = boutique3
    from boutiques.models import Membre

    autre = Membre.creer(
        boutique,
        gerant.utilisateur.__class__.objects.create_user("+22370000099", "x" * 10),
        Role.GERANT,
    )
    autre.actif = False
    autre.save()
    o = vente(caissier, [(produit, 1, 600)], remise=300, remise_autorisee_par=str(autre.pk))
    (r,) = pousser(o)
    assert r["motif"] == "permission_refusee"


# --- Annulation (SP-35) --------------------------------------------------------------------


def test_annulation_par_le_gerant_retablit_stock_et_dette(boutique3, client_de):
    boutique, gerant, caissier, _, produit, pousser = boutique3
    client = Client.objects.create(boutique=boutique, nom="Awa")
    o = vente(
        caissier, [(produit, 4, 600)], reglements=[], client_id=str(client.pk), montant_credit=2400
    )
    pousser(o)
    vid = o["payload"]["vente_id"]
    assert stock(produit) == Decimal("6")

    r = client_de(caissier).post(
        f"/api/v1/ventes/{vid}/annulation", {"motif": "erreur"}, format="json"
    )
    assert r.status_code == 403
    r = client_de(gerant).post(f"/api/v1/ventes/{vid}/annulation", {"motif": " "}, format="json")
    assert r.status_code == 400
    r = client_de(gerant).post(
        f"/api/v1/ventes/{vid}/annulation", {"motif": "Erreur de saisie"}, format="json"
    )
    assert r.status_code == 200 and r.data["statut"] == "annulee"
    assert stock(produit) == Decimal("10") == quantite_recalculee(produit)
    client.refresh_from_db()
    assert client.solde_du == 0
    entree = JournalAudit.objects.get(action="vente.annulee")
    assert entree.apres["motif"] == "Erreur de saisie" and entree.membre == gerant


def test_annulation_par_synchro_une_seule_fois(boutique3):
    _, gerant, caissier, _, produit, pousser = boutique3
    o = vente(caissier, [(produit, 2, 600)])
    pousser(o)
    payload = {"vente_id": o["payload"]["vente_id"], "motif": "Client parti"}
    a1, a2 = pousser(
        op(gerant, "vente.annuler", payload), op(gerant, "vente.annuler", payload), membre=gerant
    )
    assert a1["statut"] == a2["statut"] == "appliquee"
    assert a1["resultat"]["deja_annulee"] is False and a2["resultat"]["deja_annulee"] is True
    assert stock(produit) == Decimal("10")


def test_historique_des_ventes(boutique3, client_de, ajouter_membre, appareil_de):
    boutique, gerant, caissier, _, produit, pousser = boutique3
    autre = ajouter_membre(boutique, Role.CAISSIER)
    pousser(vente(caissier, [(produit, 1, 600)]))
    pousser(vente(autre, [(produit, 1, 600)]), membre=autre)
    tout = client_de(gerant).get("/api/v1/ventes")
    assert tout.data["total"] == 2
    a_moi = client_de(caissier).get("/api/v1/ventes")
    assert a_moi.data["total"] == 1
    detail = a_moi.data["resultats"][0]
    assert detail["numero"] == "C1-000001" and detail["lignes"][0]["libelle"] == produit.nom
    assert detail["reglements"][0]["mode"] == "especes"
    assert client_de(gerant).get("/api/v1/ventes?statut=annulee").data["total"] == 0


# --- Réceptions (SP-40) --------------------------------------------------------------------


def test_prix_moyen_pondere():
    assert nouveau_prix_moyen(Decimal("10"), 400, Decimal("10"), 500) == 450
    assert nouveau_prix_moyen(Decimal("0"), 400, Decimal("5"), 520) == 520
    assert nouveau_prix_moyen(Decimal("-2"), 400, Decimal("5"), 520) == 520
    assert nouveau_prix_moyen(Decimal("3"), 100, Decimal("1"), 101) == 100  # 100,25


def test_reception_augmente_le_stock_et_recalcule_le_cump(boutique3, client_de):
    boutique, _, _, magasinier, produit, pousser = boutique3
    fournisseur = Fournisseur.objects.create(boutique=boutique, nom="Sylla")
    payload = {
        "reception_id": str(uuid.uuid4()),
        "fournisseur_id": str(fournisseur.pk),
        "lignes": [
            {
                "ligne_id": str(uuid.uuid4()),
                "produit_id": str(produit.pk),
                "quantite": "10",
                "prix_achat_unitaire": 500,
            }
        ],
    }
    curseur = tirer(client_de(magasinier))["seq_max"]
    (r,) = pousser(op(magasinier, "reception.enregistrer", payload), membre=magasinier)
    assert r["statut"] == "appliquee" and r["resultat"]["total"] == 5000
    produit.refresh_from_db()
    assert produit.prix_achat_moyen == 450
    assert stock(produit) == Decimal("20")
    assert Reception.objects.get().fournisseur == fournisseur
    entites = {c["entite"] for c in tirer(client_de(magasinier), curseur)["changements"]}
    assert entites == {"produit", "stock"}
    assert client_de(magasinier).get("/api/v1/receptions").data["total"] == 1


def test_caissier_ne_receptionne_pas(boutique3):
    _, _, caissier, _, produit, pousser = boutique3
    payload = {
        "reception_id": str(uuid.uuid4()),
        "lignes": [
            {
                "ligne_id": str(uuid.uuid4()),
                "produit_id": str(produit.pk),
                "quantite": "1",
                "prix_achat_unitaire": 1,
            }
        ],
    }
    (r,) = pousser(op(caissier, "reception.enregistrer", payload))
    assert r["motif"] == "permission_refusee"


# --- Pull des membres, clients, fournisseurs -----------------------------------------------


def test_pull_membres_avec_empreinte_pin_des_seuls_gerants(boutique3, client_de):
    _, gerant, caissier, _, _, _ = boutique3
    gerant.pin_hache = empreinte_pin("4826")
    gerant.save()
    caissier.pin_hache = empreinte_pin("1357")
    caissier.save()
    from sync.models import noter_changement

    noter_changement(gerant.boutique, "membre", gerant.pk)
    noter_changement(gerant.boutique, "membre", caissier.pk)
    membres = {
        c["id"]: c["donnees"]
        for c in tirer(client_de(caissier))["changements"]
        if c["entite"] == "membre"
    }
    assert membres[str(gerant.pk)]["pin_empreinte"].startswith("pbkdf2_sha256$20000$")
    assert membres[str(caissier.pk)]["pin_empreinte"] is None
    assert membres[str(gerant.pk)]["role"] == "gerant"


def test_pull_clients_et_fournisseurs(boutique3, client_de):
    _, _, caissier, magasinier, _, pousser = boutique3
    cid = str(uuid.uuid4())
    pousser(op(caissier, "client.enregistrer", {"id": cid, "nom": "Awa", "plafond_credit": 5000}))
    pousser(
        op(magasinier, "fournisseur.enregistrer", {"id": str(uuid.uuid4()), "nom": "Sylla"}),
        membre=magasinier,
    )
    entites = {c["entite"]: c["donnees"] for c in tirer(client_de(caissier))["changements"]}
    assert entites["client"]["plafond_credit"] == 5000 and entites["client"]["solde_du"] == 0
    assert entites["fournisseur"]["nom"] == "Sylla"
