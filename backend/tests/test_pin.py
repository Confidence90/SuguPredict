import pytest

from audit.models import JournalAudit
from boutiques.models import Role
from boutiques.pin import verifier_pin

pytestmark = pytest.mark.django_db


def test_definir_son_pin(boutique_et_gerant, ajouter_membre, client_de):
    boutique, _ = boutique_et_gerant
    caissier = ajouter_membre(boutique, Role.CAISSIER)
    api = client_de(caissier)
    assert api.get("/api/v1/moi").data["pin_defini"] is False
    r = api.post("/api/v1/moi/pin", {"pin": "4826"}, format="json")
    assert r.status_code == 204
    caissier.refresh_from_db()
    assert verifier_pin("4826", caissier.pin_hache)
    assert caissier.pin_hache.startswith("pbkdf2_sha256$20000$")
    assert api.get("/api/v1/moi").data["pin_defini"] is True
    entree = JournalAudit.objects.get(action="membre.pin_modifie")
    assert entree.avant is None and entree.apres is None  # le PIN n'est jamais journalisé


@pytest.mark.parametrize("pin", ["123", "12345", "abcd", "0000", "1234", "9876", "7777"])
def test_pin_invalide_ou_trop_simple(boutique_et_gerant, client_de, pin):
    _, gerant = boutique_et_gerant
    r = client_de(gerant).post("/api/v1/moi/pin", {"pin": pin}, format="json")
    assert r.status_code == 400
    assert "pin" in r.data["champs"]


def test_pin_exige_une_boutique(creer_utilisateur, api):
    from boutiques.jetons import jetons_utilisateur

    u = creer_utilisateur()
    api.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons_utilisateur(u)['acces']}")
    assert api.post("/api/v1/moi/pin", {"pin": "4826"}, format="json").status_code == 403
