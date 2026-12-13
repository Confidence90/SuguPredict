"""SP-04 — Les données d'une boutique sont invisibles des autres boutiques."""

import pytest

pytestmark = pytest.mark.django_db


@pytest.fixture
def deux_boutiques(creer_boutique, ajouter_membre):
    a, gerant_a = creer_boutique("Boutique A")
    b, gerant_b = creer_boutique("Boutique B")
    caissier_b = ajouter_membre(b, "caissier")
    return gerant_a, gerant_b, caissier_b


def test_la_liste_ne_montre_que_sa_boutique(deux_boutiques, client_de):
    gerant_a, gerant_b, caissier_b = deux_boutiques
    r = client_de(gerant_a).get("/api/v1/membres")
    assert r.status_code == 200
    assert {m["id"] for m in r.data["resultats"]} == {str(gerant_a.id)}


@pytest.mark.parametrize("methode", ["get", "patch"])
def test_un_objet_d_une_autre_boutique_renvoie_404(methode, deux_boutiques, client_de):
    gerant_a, _, caissier_b = deux_boutiques
    client = client_de(gerant_a)
    r = getattr(client, methode)(
        f"/api/v1/membres/{caissier_b.id}", {"actif": False}, format="json"
    )
    assert r.status_code == 404
    caissier_b.refresh_from_db()
    assert caissier_b.actif


def test_la_boutique_courante_vient_du_jeton_pas_du_corps(deux_boutiques, client_de):
    gerant_a, gerant_b, _ = deux_boutiques
    r = client_de(gerant_a).patch(
        "/api/v1/boutique", {"id": str(gerant_b.boutique_id), "nom": "Nouveau nom"}, format="json"
    )
    assert r.status_code == 200
    gerant_a.boutique.refresh_from_db()
    gerant_b.boutique.refresh_from_db()
    assert gerant_a.boutique.nom == "Nouveau nom"
    assert gerant_b.boutique.nom == "Boutique B"


def test_un_appareil_ne_passe_pas_d_une_boutique_a_l_autre(deux_boutiques, client_de):
    import uuid

    gerant_a, gerant_b, _ = deux_boutiques
    id_appareil = str(uuid.uuid4())
    assert (
        client_de(gerant_a)
        .post("/api/v1/appareils", {"id": id_appareil, "modele": "Tecno"}, format="json")
        .status_code
        == 200
    )
    r = client_de(gerant_b).post("/api/v1/appareils", {"id": id_appareil}, format="json")
    assert r.status_code == 409
    assert r.data["code"] == "appareil_autre_boutique"


def test_jeton_falsifie_avec_le_membre_d_une_autre_personne(deux_boutiques):
    """Un jeton dont le membre_id n'appartient pas à l'utilisateur est refusé."""
    from rest_framework.test import APIClient
    from rest_framework_simplejwt.tokens import RefreshToken

    gerant_a, gerant_b, _ = deux_boutiques
    jeton = RefreshToken.for_user(gerant_a.utilisateur)
    jeton["membre_id"] = str(gerant_b.id)  # signé correctement, mais incohérent
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {jeton.access_token}")
    r = client.get("/api/v1/membres")
    assert r.status_code == 401
