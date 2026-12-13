"""SP-03, SP-05 et utilitaires communs."""

import pytest
from django.core.exceptions import ValidationError

from comptes.telephone import normaliser_telephone


@pytest.mark.parametrize(
    "saisie,attendu",
    [
        ("76 12 34 56", "+22376123456"),
        ("76123456", "+22376123456"),
        ("+223 76 12 34 56", "+22376123456"),
        ("0022376123456", "+22376123456"),
        ("+33 6 12 34 56 78", "+33612345678"),
    ],
)
def test_normalisation_telephone(saisie, attendu):
    assert normaliser_telephone(saisie) == attendu


@pytest.mark.parametrize("saisie", ["", "123", "abcdefgh", "+0123456789"])
def test_telephone_invalide(saisie):
    with pytest.raises(ValidationError):
        normaliser_telephone(saisie)


@pytest.mark.django_db
def test_sante_et_identifiant_de_requete(api):
    r = api.get("/api/v1/sante")
    assert r.status_code == 200 and r.json() == {"statut": "ok"}
    assert len(r["X-Request-ID"]) == 32
    r = api.get("/api/v1/sante", HTTP_X_REQUEST_ID="essai-12345678")
    assert r["X-Request-ID"] == "essai-12345678"


@pytest.mark.django_db
def test_schema_openapi_publie(api):
    r = api.get("/api/v1/schema/", HTTP_ACCEPT="application/vnd.oai.openapi+json")
    assert r.status_code == 200
    chemins = r.json()["paths"]
    for chemin in (
        "/api/v1/auth/inscription",
        "/api/v1/auth/connexion",
        "/api/v1/membres",
        "/api/v1/moi",
        "/api/v1/boutique",
    ):
        assert chemin in chemins


@pytest.mark.django_db
def test_route_inconnue_format_d_erreur(api, creer_boutique, client_de):
    _, gerant = creer_boutique()
    r = client_de(gerant).get("/api/v1/membres/00000000-0000-0000-0000-000000000000")
    assert r.status_code == 404
    assert set(r.data) == {"code", "message", "champs"}
    assert r.data["code"] == "introuvable"


@pytest.mark.django_db
def test_lecture_par_boutique_exige_une_boutique():
    from commun.models import RequeteBoutique
    from comptes.models import Utilisateur

    with pytest.raises(ValueError):
        RequeteBoutique(model=Utilisateur).de_la_boutique(None)
