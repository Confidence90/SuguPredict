import uuid
from decimal import Decimal

import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from catalogue.models import Unite
from catalogue.texte import normaliser_recherche
from stock.models import MouvementStock
from stock.services import quantite_recalculee
from sync.models import Changement

pytestmark = pytest.mark.django_db


def test_normaliser_recherche():
    assert normaliser_recherche("  Café   Été  ") == "cafe ete"
    assert normaliser_recherche("HUILE Dinor 1L") == "huile dinor 1l"


def test_une_boutique_recoit_les_unites_courantes(boutique_et_gerant):
    boutique, _ = boutique_et_gerant
    codes = set(Unite.objects.filter(boutique=boutique).values_list("code", flat=True))
    assert codes == {"piece", "paquet", "carton", "sac", "kg", "litre"}
    assert Unite.objects.get(boutique=boutique, code="kg").decimale is True
    assert Changement.objects.filter(boutique=boutique, entite="unite").count() == 6


def _unite(boutique, code="piece"):
    return str(Unite.objects.get(boutique=boutique, code=code).pk)


def test_le_gerant_cree_un_produit_avec_stock_initial(boutique_et_gerant, client_de):
    boutique, gerant = boutique_et_gerant
    api = client_de(gerant)
    cat = api.post("/api/v1/categories", {"nom": "Épicerie"}, format="json")
    assert cat.status_code == 201
    id_client = str(uuid.uuid4())
    r = api.post(
        "/api/v1/produits",
        {
            "id": id_client,
            "nom": "  Lait   Nido 400 g ",
            "categorie": cat.data["id"],
            "unite": _unite(boutique),
            "prix_vente": 2500,
            "prix_achat_moyen": 2100,
            "seuil_minimum": "5",
            "stock_initial": "24",
        },
        format="json",
    )
    assert r.status_code == 201, r.data
    assert r.data["id"] == id_client
    assert r.data["nom"] == "Lait Nido 400 g"
    assert r.data["quantite_stock"] == "24.000"
    assert r.data["version"] == 1
    mouvement = MouvementStock.objects.get(produit_id=id_client)
    assert mouvement.type == "stock_initial" and mouvement.cree_par == gerant
    entites = set(Changement.objects.filter(entite_id=id_client).values_list("entite", flat=True))
    assert entites == {"produit", "stock"}


def test_produit_sans_stock_initial_a_un_stock_a_zero(boutique_et_gerant, client_de):
    boutique, gerant = boutique_et_gerant
    r = client_de(gerant).post(
        "/api/v1/produits",
        {"nom": "Savon", "unite": _unite(boutique), "prix_vente": 300},
        format="json",
    )
    assert r.status_code == 201
    assert r.data["quantite_stock"] == "0.000"


@pytest.mark.parametrize("role", [Role.CAISSIER, Role.MAGASINIER, Role.COMPTABLE])
def test_seul_le_gerant_modifie_le_catalogue(boutique_et_gerant, ajouter_membre, client_de, role):
    boutique, _ = boutique_et_gerant
    api = client_de(ajouter_membre(boutique, role))
    r = api.post(
        "/api/v1/produits",
        {"nom": "Savon", "unite": _unite(boutique), "prix_vente": 300},
        format="json",
    )
    assert r.status_code == 403
    assert api.get("/api/v1/produits").status_code == 200


def test_unite_entiere_refuse_un_stock_fractionne(boutique_et_gerant, client_de):
    boutique, gerant = boutique_et_gerant
    r = client_de(gerant).post(
        "/api/v1/produits",
        {"nom": "Savon", "unite": _unite(boutique), "prix_vente": 300, "stock_initial": "1.5"},
        format="json",
    )
    assert r.status_code == 400
    assert "stock_initial" in r.data["champs"]


def test_unite_et_categorie_d_une_autre_boutique_refusees(
    boutique_et_gerant, creer_boutique, client_de
):
    boutique, gerant = boutique_et_gerant
    autre, _ = creer_boutique("Autre")
    r = client_de(gerant).post(
        "/api/v1/produits",
        {"nom": "Savon", "unite": _unite(autre), "prix_vente": 300},
        format="json",
    )
    assert r.status_code == 400
    assert "unite" in r.data["champs"]


def test_code_barres_unique_par_boutique(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    creer_produit(boutique, code_barres="6111000000017")
    r = client_de(gerant).post(
        "/api/v1/produits",
        {
            "nom": "Autre",
            "unite": _unite(boutique),
            "prix_vente": 1,
            "code_barres": "6111000000017",
        },
        format="json",
    )
    assert r.status_code == 400 and "code_barres" in r.data["champs"]


def test_identifiant_client_deja_pris_refuse(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    existant = creer_produit(boutique)
    r = client_de(gerant).post(
        "/api/v1/produits",
        {"id": str(existant.pk), "nom": "X", "unite": _unite(boutique), "prix_vente": 1},
        format="json",
    )
    assert r.status_code == 400 and "id" in r.data["champs"]


def test_categorie_en_double_refusee(boutique_et_gerant, client_de):
    _, gerant = boutique_et_gerant
    api = client_de(gerant)
    assert api.post("/api/v1/categories", {"nom": "Boissons"}, format="json").status_code == 201
    r = api.post("/api/v1/categories", {"nom": "boissons"}, format="json")
    assert r.status_code == 400


def test_recherche_sans_accents_et_par_code_barres(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    creer_produit(boutique, nom="Café Touba", code_barres="123")
    creer_produit(boutique, nom="Sucre en morceaux")
    api = client_de(gerant)
    noms = [p["nom"] for p in api.get("/api/v1/produits?q=CAFE").data["resultats"]]
    assert noms == ["Café Touba"]
    noms = [p["nom"] for p in api.get("/api/v1/produits?q=123").data["resultats"]]
    assert noms == ["Café Touba"]


def test_produits_sous_le_seuil(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    creer_produit(boutique, nom="Bas", stock="2", seuil_minimum=Decimal("5"))
    creer_produit(boutique, nom="Haut", stock="20", seuil_minimum=Decimal("5"))
    r = client_de(gerant).get("/api/v1/produits?sous_seuil=1")
    assert [p["nom"] for p in r.data["resultats"]] == ["Bas"]


def test_changement_de_prix_inscrit_a_l_audit(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique, prix=2500)
    r = client_de(gerant).patch(
        f"/api/v1/produits/{produit.pk}", {"prix_vente": 2600}, format="json"
    )
    assert r.status_code == 200
    assert r.data["version"] == 2
    entree = JournalAudit.objects.get(action="produit.prix_modifie")
    assert entree.avant["prix_vente"] == 2500 and entree.apres["prix_vente"] == 2600
    assert entree.membre == gerant and entree.objet_id == str(produit.pk)


def test_modification_sans_changement_de_prix_sans_audit(
    boutique_et_gerant, creer_produit, client_de
):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique)
    client_de(gerant).patch(f"/api/v1/produits/{produit.pk}", {"nom": "Lait"}, format="json")
    assert not JournalAudit.objects.exists()


def test_version_ancienne_appliquee_et_conflit_note(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique)
    api = client_de(gerant)
    api.patch(f"/api/v1/produits/{produit.pk}", {"nom": "A"}, format="json")
    r = api.patch(f"/api/v1/produits/{produit.pk}", {"nom": "B", "version_base": 1}, format="json")
    assert r.status_code == 200 and r.data["nom"] == "B" and r.data["version"] == 3
    assert JournalAudit.objects.filter(action="sync.conflit").count() == 1


def test_archivage_masque_le_produit_et_s_audite(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique)
    api = client_de(gerant)
    api.patch(f"/api/v1/produits/{produit.pk}", {"archive": True}, format="json")
    assert api.get("/api/v1/produits").data["total"] == 0
    assert api.get("/api/v1/produits?archives=1").data["total"] == 1
    assert JournalAudit.objects.filter(action="produit.archive").exists()


def test_pas_de_suppression(boutique_et_gerant, creer_produit, client_de):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique)
    assert client_de(gerant).delete(f"/api/v1/produits/{produit.pk}").status_code == 405


def test_stock_initial_modifiable_seulement_a_la_creation(
    boutique_et_gerant, creer_produit, client_de
):
    boutique, gerant = boutique_et_gerant
    produit = creer_produit(boutique)
    r = client_de(gerant).patch(
        f"/api/v1/produits/{produit.pk}", {"stock_initial": "3"}, format="json"
    )
    assert r.status_code == 400


def test_cache_du_stock_egal_au_journal(boutique_et_gerant, creer_produit):
    boutique, _ = boutique_et_gerant
    produit = creer_produit(boutique, stock="7.5", unite="kg")
    produit.refresh_from_db()
    assert produit.stock.quantite == quantite_recalculee(produit) == Decimal("7.5")


def test_produit_d_une_autre_boutique_introuvable(creer_boutique, creer_produit, client_de):
    a, gerant_a = creer_boutique("A")
    b, _ = creer_boutique("B")
    produit_b = creer_produit(b)
    api = client_de(gerant_a)
    assert api.get(f"/api/v1/produits/{produit_b.pk}").status_code == 404
    assert api.patch(f"/api/v1/produits/{produit_b.pk}", {"nom": "x"}).status_code == 404
    assert api.get("/api/v1/produits").data["total"] == 0
