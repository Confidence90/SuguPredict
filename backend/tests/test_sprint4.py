"""Sprint 4 : ajustements, inventaires, historique et valeur du stock, dettes, remboursements,
dépenses, opérations rejetées, double authentification des admins."""

import uuid
from decimal import Decimal

import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from catalogue.models import Categorie
from comptes import mfa
from finance.models import Depense
from stock.models import Inventaire, MouvementStock
from stock.services import quantite_recalculee
from tests.test_sprint3 import op
from tests.test_sync import stock, vente
from tiers.models import Client

pytestmark = pytest.mark.django_db


@pytest.fixture
def b4(boutique_et_gerant, ajouter_membre, creer_produit, client_de, appareil_de):
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    magasinier = ajouter_membre(boutique, Role.MAGASINIER)
    comptable = ajouter_membre(boutique, Role.COMPTABLE)
    boissons = Categorie.objects.create(boutique=boutique, nom="Boissons")
    lait = creer_produit(boutique, prix=600, stock="10", seuil_minimum=Decimal("12"))
    lait.prix_achat_moyen = 400
    lait.save()
    eau = creer_produit(boutique, nom="Eau 1,5 l", prix=300, stock="24", categorie=boissons)
    eau.prix_achat_moyen = 200
    eau.save()
    riz = creer_produit(boutique, nom="Riz", prix=500, stock="50", unite="kg")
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

    class B:
        pass

    b = B()
    b.__dict__.update(locals())
    return b


def ajustement(produit, quantite, motif="casse", note=""):
    return {
        "ajustement_id": str(uuid.uuid4()),
        "produit_id": str(produit.pk),
        "quantite": quantite,
        "motif": motif,
        "note": note,
    }


# --- SP-41 Ajustements ---------------------------------------------------------------------


def test_ajustement_avec_motif(b4):
    (r,) = b4.pousser(
        op(b4.magasinier, "stock.ajuster", ajustement(b4.lait, "-2")), membre=b4.magasinier
    )
    assert r["statut"] == "appliquee", r
    assert stock(b4.lait) == Decimal("8")
    m = MouvementStock.objects.get(pk=r["resultat"]["ajustement_id"])
    assert (m.type, m.motif, m.cree_par) == ("ajustement", "casse", b4.magasinier)


@pytest.mark.parametrize(
    ("donnees", "membre", "motif"),
    [
        ({"quantite": "0"}, "magasinier", "donnees_invalides"),
        ({"motif": "cadeau"}, "magasinier", "donnees_invalides"),
        ({"motif": "autre", "note": ""}, "magasinier", "donnees_invalides"),
        ({"quantite": "-1.5"}, "magasinier", "donnees_invalides"),  # pièce non fractionnable
        ({}, "caissier", "permission_refusee"),
    ],
)
def test_ajustement_refuse(b4, donnees, membre, motif):
    m = getattr(b4, membre)
    payload = {**ajustement(b4.lait, "-1"), **donnees}
    (r,) = b4.pousser(op(m, "stock.ajuster", payload), membre=m)
    assert (r["statut"], r["motif"]) == ("rejetee", motif)
    assert stock(b4.lait) == Decimal("10")


# --- SP-42 Inventaire ----------------------------------------------------------------------


def test_inventaire_guide_reprise_et_validation(b4, client_de):
    inv = str(uuid.uuid4())
    # Premier passage : catégorie Boissons, puis reprise plus tard avec le lait.
    b4.pousser(
        op(
            b4.magasinier,
            "inventaire.compter",
            {
                "inventaire_id": inv,
                "categories": [str(b4.boissons.pk)],
                "lignes": [{"produit_id": str(b4.eau.pk), "quantite_comptee": "20"}],
            },
        ),
        membre=b4.magasinier,
    )
    (r,) = b4.pousser(
        op(
            b4.magasinier,
            "inventaire.compter",
            {
                "inventaire_id": inv,
                "lignes": [
                    {"produit_id": str(b4.lait.pk), "quantite_comptee": "11"},
                    {"produit_id": str(b4.eau.pk), "quantite_comptee": "21"},
                ],
            },
        ),
        membre=b4.magasinier,
    )
    assert r["resultat"]["lignes"] == 2

    detail = client_de(b4.gerant).get(f"/api/v1/inventaires/{inv}").data
    lignes = {lg["produit_nom"]: lg for lg in detail["lignes"]}
    assert lignes["Eau 1,5 l"]["ecart"] == "-3.000"
    assert lignes["Eau 1,5 l"]["valeur_ecart"] == -600
    assert lignes["Lait Nido 400 g"]["valeur_ecart"] == 400
    assert detail["valeur_ecarts"] == -200

    # Le magasinier ne valide pas ; le gérant oui, et une seule fois.
    assert client_de(b4.magasinier).post(f"/api/v1/inventaires/{inv}/validation").status_code == 403
    # Une vente entre le comptage et la validation : l'écart se mesure au stock du moment.
    b4.pousser(vente(b4.caissier, [(b4.eau, "1", 300)]))
    r = client_de(b4.gerant).post(f"/api/v1/inventaires/{inv}/validation")
    assert r.status_code == 200, r.data
    assert r.data["statut"] == "valide"
    assert stock(b4.eau) == Decimal("21") and stock(b4.lait) == Decimal("11")
    assert stock(b4.riz) == Decimal("50")  # non compté : inchangé
    assert quantite_recalculee(b4.eau) == Decimal("21")
    assert JournalAudit.objects.filter(action="inventaire.valide").count() == 1
    client_de(b4.gerant).post(f"/api/v1/inventaires/{inv}/validation")
    assert MouvementStock.objects.filter(type="inventaire").count() == 2

    # Comptage arrivé après la validation : refusé, rien ne bouge.
    (r,) = b4.pousser(
        op(
            b4.magasinier,
            "inventaire.compter",
            {
                "inventaire_id": inv,
                "lignes": [{"produit_id": str(b4.eau.pk), "quantite_comptee": "1"}],
            },
        ),
        membre=b4.magasinier,
    )
    assert (r["statut"], r["motif"]) == ("rejetee", "inventaire_valide")
    assert stock(b4.eau) == Decimal("21")


def test_inventaire_valide_hors_ligne_par_le_gerant(b4):
    inv = str(uuid.uuid4())
    b4.pousser(
        op(
            b4.gerant,
            "inventaire.compter",
            {
                "inventaire_id": inv,
                "lignes": [{"produit_id": str(b4.riz.pk), "quantite_comptee": "47.5"}],
            },
        ),
        op(b4.gerant, "inventaire.valider", {"inventaire_id": inv}),
        membre=b4.gerant,
    )
    assert Inventaire.objects.get(pk=inv).statut == "valide"
    assert stock(b4.riz) == Decimal("47.5")


# --- SP-43, SP-44, SP-45 Historique, seuil, valeur -----------------------------------------


def test_historique_d_un_produit(b4, client_de):
    b4.pousser(vente(b4.caissier, [(b4.lait, "2", 600)]))
    b4.pousser(op(b4.gerant, "stock.ajuster", ajustement(b4.lait, "-1", "vol")), membre=b4.gerant)
    r = client_de(b4.magasinier).get(f"/api/v1/produits/{b4.lait.pk}/mouvements")
    assert r.status_code == 200
    types = [m["type"] for m in r.data["resultats"]]
    assert set(types) == {"ajustement", "vente", "stock_initial"}
    assert r.data["resultats"][-1]["type"] == "stock_initial"
    assert (
        client_de(b4.caissier).get(f"/api/v1/produits/{b4.lait.pk}/mouvements").status_code == 403
    )
    assert (
        client_de(b4.comptable).get(f"/api/v1/produits/{b4.lait.pk}/mouvements").status_code == 200
    )


def test_stock_sous_seuil_et_valeur(b4, client_de):
    r = client_de(b4.caissier).get("/api/v1/stock")
    assert r.status_code == 200
    d = r.data
    assert d["produits"][0]["nom"] == "Lait Nido 400 g"
    assert d["produits"][0]["sous_seuil"] is True
    assert d["produits"][0]["a_commander"] == "2.000"
    assert d["sous_seuil"] == 1
    # 10 × 400 + 24 × 200 + 50 × 0
    assert d["valeur_totale"] == 8800
    par_cat = {c["nom"]: c["valeur"] for c in d["par_categorie"]}
    assert par_cat == {"Boissons": 4800, "Sans catégorie": 4000}


# --- SP-51, SP-52 Dettes et remboursements -------------------------------------------------


def _client_debiteur(b4, montant=3000):
    client = Client.objects.create(boutique=b4.boutique, nom="Moussa", plafond_credit=10000)
    reglements = (
        [{"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": 3000 - montant}]
        if montant < 3000
        else []
    )
    (r,) = b4.pousser(
        vente(
            b4.caissier,
            [(b4.lait, "5", 600)],
            reglements=reglements,
            client_id=str(client.pk),
            montant_credit=montant,
        )
    )
    assert r["statut"] == "appliquee", r
    client.refresh_from_db()
    return client


def remboursement(client, montant, mode="especes"):
    return {
        "remboursement_id": str(uuid.uuid4()),
        "client_id": str(client.pk),
        "montant": montant,
        "mode": mode,
    }


def test_debiteurs_et_remboursement_partiel_puis_total(b4, client_de):
    client = _client_debiteur(b4)
    assert client.solde_du == 3000 and client.dette_depuis is not None
    r = client_de(b4.gerant).get("/api/v1/clients?debiteurs=1")
    assert r.data["resultats"][0]["dette_depuis"] is not None

    (r,) = b4.pousser(op(b4.caissier, "remboursement.enregistrer", remboursement(client, 1000)))
    assert r["resultat"]["solde_apres"] == 2000
    client.refresh_from_db()
    assert client.solde_du == 2000 and client.dette_depuis is not None

    b4.pousser(
        op(
            b4.caissier,
            "remboursement.enregistrer",
            remboursement(client, 2000, "mobile_money_declare"),
        )
    )
    client.refresh_from_db()
    assert client.solde_du == 0 and client.dette_depuis is None
    h = client_de(b4.caissier).get(f"/api/v1/remboursements?client={client.pk}").data
    assert [x["montant"] for x in h["resultats"]] == [2000, 1000]
    assert client_de(b4.gerant).get("/api/v1/clients?debiteurs=1").data["resultats"] == []


def test_tri_des_debiteurs_par_anciennete(b4, client_de):
    ancien = _client_debiteur(b4, 1000)
    recent = Client.objects.create(boutique=b4.boutique, nom="Fanta")
    v = vente(
        b4.caissier,
        [(b4.lait, "5", 600)],
        numero=2,
        reglements=[],
        client_id=str(recent.pk),
        montant_credit=3000,
    )
    o = v
    o["occurred_at"] = "2027-02-04T09:00:00Z"
    b4.pousser(o)
    par_montant = client_de(b4.gerant).get("/api/v1/clients?debiteurs=1").data["resultats"]
    assert [c["nom"] for c in par_montant] == ["Fanta", "Moussa"]
    par_age = (
        client_de(b4.gerant).get("/api/v1/clients?debiteurs=1&tri=anciennete").data["resultats"]
    )
    assert [c["nom"] for c in par_age] == ["Moussa", "Fanta"]
    assert ancien.pk != recent.pk


def test_remboursement_superieur_a_la_dette_accepte_et_signale(b4):
    client = _client_debiteur(b4, 1000)
    (r,) = b4.pousser(op(b4.caissier, "remboursement.enregistrer", remboursement(client, 1500)))
    assert r["statut"] == "appliquee"
    client.refresh_from_db()
    assert client.solde_du == -500
    assert JournalAudit.objects.filter(action="client.solde_negatif").exists()


def test_remboursement_refuse_au_magasinier_et_client_inconnu(b4):
    client = _client_debiteur(b4)
    (r,) = b4.pousser(
        op(b4.magasinier, "remboursement.enregistrer", remboursement(client, 100)),
        membre=b4.magasinier,
    )
    assert r["motif"] == "permission_refusee"
    autre = remboursement(client, 100)
    autre["client_id"] = str(uuid.uuid4())
    (r,) = b4.pousser(op(b4.caissier, "remboursement.enregistrer", autre))
    assert r["motif"] == "donnees_invalides"


# --- SP-50 Dépenses ------------------------------------------------------------------------


def test_depenses_gerant_seul_et_modification_tracee(b4, client_de):
    did = str(uuid.uuid4())
    payload = {
        "id": did,
        "categorie": "transport",
        "montant": 2500,
        "date": "2027-02-03",
        "note": "Taxi",
    }
    (r,) = b4.pousser(op(b4.caissier, "depense.enregistrer", payload))
    assert r["motif"] == "permission_refusee"
    (r,) = b4.pousser(op(b4.gerant, "depense.enregistrer", payload), membre=b4.gerant)
    assert r["statut"] == "appliquee"
    (r,) = b4.pousser(
        op(b4.gerant, "depense.enregistrer", {"id": did, "montant": 3000}), membre=b4.gerant
    )
    assert Depense.objects.get(pk=did).montant == 3000
    trace = JournalAudit.objects.get(action="depense.modifiee")
    assert trace.avant == {"montant": "2500", "version": "1"} or trace.avant["montant"] == "2500"

    liste = client_de(b4.gerant).get("/api/v1/depenses?du=2027-02-01&au=2027-02-28").data
    assert [d["montant"] for d in liste["resultats"]] == [3000]
    b4.pousser(op(b4.gerant, "depense.enregistrer", {"id": did, "archive": True}), membre=b4.gerant)
    assert client_de(b4.gerant).get("/api/v1/depenses").data["resultats"] == []
    assert JournalAudit.objects.filter(action="depense.archivee").exists()
    assert client_de(b4.caissier).get("/api/v1/depenses").status_code == 403


# --- SP-63, SP-64 Conflits et rejets -------------------------------------------------------


def test_deux_telephones_ajustent_le_meme_produit_rien_n_est_ecrase(b4):
    b4.pousser(op(b4.magasinier, "stock.ajuster", ajustement(b4.lait, "-1")), membre=b4.magasinier)
    b4.pousser(
        op(b4.gerant, "stock.ajuster", ajustement(b4.lait, "-2", "peremption")), membre=b4.gerant
    )
    assert stock(b4.lait) == Decimal("7") == quantite_recalculee(b4.lait)


def test_rejets_visibles_par_le_gerant(b4, client_de):
    b4.pousser(op(b4.caissier, "stock.ajuster", ajustement(b4.lait, "-1")))
    r = client_de(b4.gerant).get("/api/v1/sync/rejets")
    assert r.status_code == 200
    rejet = r.data["resultats"][0]
    assert (rejet["type"], rejet["motif"]) == ("stock.ajuster", "permission_refusee")
    assert rejet["auteur"] == b4.caissier.utilisateur.nom_complet
    assert client_de(b4.caissier).get("/api/v1/sync/rejets").status_code == 403


# --- SP-83 Double authentification ---------------------------------------------------------


def test_totp_vecteur_rfc6238():
    # RFC 6238, annexe B : secret ASCII « 12345678901234567890 », T = 59 s → 94287082 (8 ch.).
    import base64

    secret = base64.b32encode(b"12345678901234567890").decode()
    assert mfa.code_totp(secret, 59 // 30) == "287082"


def test_admin_plateforme_doit_configurer_puis_donner_son_code(api, creer_utilisateur):
    from conftest import MOT_DE_PASSE

    admin = creer_utilisateur()
    admin.est_admin_plateforme = True
    admin.save()
    identifiants = {"telephone": admin.telephone, "mot_de_passe": MOT_DE_PASSE}

    r = api.post("/api/v1/auth/connexion", identifiants, format="json")
    assert (r.status_code, r.data["code"]) == (403, "mfa_a_configurer")
    r = api.post("/api/v1/auth/mfa/configuration", identifiants, format="json")
    assert r.status_code == 200 and r.data["uri"].startswith("otpauth://totp/")
    secret = r.data["secret"]

    r = api.post("/api/v1/auth/connexion", identifiants, format="json")
    assert (r.status_code, r.data["code"]) == (401, "mfa_requis")
    code = mfa.code_totp(secret, mfa.pas_courant())
    r = api.post("/api/v1/auth/connexion", {**identifiants, "code_mfa": code}, format="json")
    assert r.status_code == 200
    # Rejeu du même code refusé ; le secret n'est plus jamais renvoyé.
    r = api.post("/api/v1/auth/connexion", {**identifiants, "code_mfa": code}, format="json")
    assert r.status_code == 401
    from django.core.cache import cache

    cache.clear()  # limite de 5 tentatives de connexion par minute
    r = api.post("/api/v1/auth/mfa/configuration", identifiants, format="json")
    assert (r.status_code, r.data["code"]) == (409, "mfa_deja_active")


def test_commercant_sans_double_authentification(api, creer_utilisateur):
    from conftest import MOT_DE_PASSE

    u = creer_utilisateur()
    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": u.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    assert r.status_code == 200
    r = api.post(
        "/api/v1/auth/mfa/configuration",
        {"telephone": u.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    assert r.data["code"] == "mfa_non_concerne"


def test_admin_django_exige_le_code(client, creer_utilisateur, settings):
    from conftest import MOT_DE_PASSE

    settings.STORAGES = {
        **settings.STORAGES,
        "staticfiles": {"BACKEND": "django.contrib.staticfiles.storage.StaticFilesStorage"},
    }
    admin = creer_utilisateur()
    admin.is_staff = admin.is_superuser = admin.est_admin_plateforme = True
    admin.mfa_secret = mfa.generer_secret()
    admin.mfa_active = True
    admin.save()
    formulaire = {"username": admin.telephone, "password": MOT_DE_PASSE, "code_mfa": "000000"}
    r = client.post("/admin/login/?next=/admin/", formulaire)
    assert r.status_code == 200 and "incorrect" in r.content.decode()
    formulaire["code_mfa"] = mfa.code_totp(admin.mfa_secret, mfa.pas_courant())
    r = client.post("/admin/login/?next=/admin/", formulaire)
    assert r.status_code == 302
