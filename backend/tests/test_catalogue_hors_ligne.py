"""Catalogue modifié hors ligne : opérations produit / catégorie / unité de /sync/push."""

import uuid
from decimal import Decimal

import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from catalogue.models import Categorie, Produit, Unite
from sync.models import Changement

pytestmark = pytest.mark.django_db

HEURE = "2027-02-03T10:41:07Z"


def op(membre, type_, payload):
    return {
        "op_id": str(uuid.uuid4()),
        "type": type_,
        "occurred_at": HEURE,
        "membre_id": str(membre.pk),
        "payload": payload,
    }


@pytest.fixture
def envoi(boutique_et_gerant, ajouter_membre, client_de, appareil_de):
    boutique, gerant = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)

    def pousser(*operations, membre=gerant):
        r = client_de(membre).post(
            "/api/v1/sync/push",
            {"appareil_id": str(appareil_de(membre).pk), "operations": list(operations)},
            format="json",
        )
        assert r.status_code == 200, r.data
        return r.data["resultats"]

    return boutique, gerant, caissier, pousser


def test_creation_produit_avec_categorie_et_unite_creees_hors_ligne(envoi):
    boutique, gerant, _, pousser = envoi
    cat, unite, produit = (str(uuid.uuid4()) for _ in range(3))
    res = pousser(
        op(gerant, "categorie.enregistrer", {"id": cat, "nom": "Légumes"}),
        op(
            gerant,
            "unite.enregistrer",
            {"id": unite, "code": "botte", "libelle": "Botte", "decimale": False},
        ),
        op(
            gerant,
            "produit.enregistrer",
            {
                "id": produit,
                "nom": "Oignons",
                "categorie": cat,
                "unite": unite,
                "prix_vente": 500,
                "prix_achat_moyen": 350,
                "seuil_minimum": "5.000",
                "stock_initial": "20.000",
            },
        ),
    )
    assert [r["statut"] for r in res] == ["appliquee"] * 3, res
    p = Produit.objects.get(pk=produit)
    assert p.boutique == boutique and p.categorie_id == uuid.UUID(cat)
    assert p.stock.quantite == Decimal("20")
    assert Categorie.objects.filter(pk=cat, boutique=boutique).exists()
    assert Unite.objects.filter(pk=unite, code="botte").exists()
    assert Changement.objects.filter(boutique=boutique, entite="produit", entite_id=p.pk).exists()


def test_modification_partielle_prix_audite_et_conflit_note(envoi, creer_produit):
    boutique, gerant, _, pousser = envoi
    p = creer_produit(boutique, prix=1000)
    version = p.version
    Produit.objects.filter(pk=p.pk).update(version=version + 1)  # modifié ailleurs
    res = pousser(
        op(
            gerant,
            "produit.enregistrer",
            {"id": str(p.pk), "prix_vente": 1200, "version_base": version},
        )
    )
    assert res[0]["statut"] == "appliquee", res
    p.refresh_from_db()
    assert p.prix_vente == 1200 and p.nom == "Lait Nido 400 g"
    actions = set(JournalAudit.objects.filter(boutique=boutique).values_list("action", flat=True))
    assert {"produit.prix_modifie", "sync.conflit"} <= actions


def test_caissier_ne_modifie_pas_le_catalogue(envoi, creer_produit):
    boutique, _, caissier, pousser = envoi
    p = creer_produit(boutique)
    res = pousser(
        op(caissier, "produit.enregistrer", {"id": str(p.pk), "nom": "Autre"}), membre=caissier
    )
    assert res[0]["statut"] == "rejetee"
    p.refresh_from_db()
    assert p.nom == "Lait Nido 400 g"


def test_code_barres_en_double_refuse(envoi, creer_produit):
    boutique, gerant, _, pousser = envoi
    creer_produit(boutique, code_barres="6111111111111")
    unite = Unite.objects.get(boutique=boutique, code="piece")
    res = pousser(
        op(
            gerant,
            "produit.enregistrer",
            {
                "id": str(uuid.uuid4()),
                "nom": "Doublon",
                "unite": str(unite.pk),
                "prix_vente": 100,
                "code_barres": "6111111111111",
            },
        )
    )
    assert res[0]["statut"] == "rejetee"
    assert "code" in res[0]["motif"].lower() or res[0]["motif"]


def test_produit_d_une_autre_boutique_refuse(envoi, creer_boutique, creer_produit):
    _, gerant, _, pousser = envoi
    autre, _ = creer_boutique("Autre")
    p = creer_produit(autre)
    res = pousser(op(gerant, "produit.enregistrer", {"id": str(p.pk), "prix_vente": 1}))
    assert res[0]["statut"] == "rejetee"
    p.refresh_from_db()
    assert p.prix_vente == 2500


def test_archivage_journalise(envoi, creer_produit):
    boutique, gerant, _, pousser = envoi
    p = creer_produit(boutique)
    pousser(op(gerant, "produit.enregistrer", {"id": str(p.pk), "archive": True}))
    p.refresh_from_db()
    assert p.archive
    assert JournalAudit.objects.filter(action="produit.archive", objet_id=str(p.pk)).exists()
