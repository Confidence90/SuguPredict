"""SP-13 — Matrice des droits : chaque rôle ne fait que ce qui le concerne."""

import pytest

from boutiques.models import Role
from boutiques.permissions import PERMISSIONS_PAR_ACTION, permissions_du_role, role_autorise

pytestmark = pytest.mark.django_db

# Copie de la matrice de docs/conception/03-roles-et-permissions.md : toute modification de la
# matrice dans le code doit être faite volontairement ici aussi, et dans la documentation.
# fmt: off
MATRICE_ATTENDUE = {
    #                                  gérant caissier magasinier comptable
    "boutique.modifier":              (1, 0, 0, 0),
    "membres.gerer":                  (1, 0, 0, 0),
    "catalogue.consulter":            (1, 1, 1, 1),
    "catalogue.modifier":             (1, 0, 0, 0),
    "prix.modifier":                  (1, 0, 0, 0),
    "ventes.enregistrer":             (1, 1, 0, 0),
    "ventes.remise":                  (1, 1, 0, 0),
    "ventes.remise_hors_plafond":     (1, 0, 0, 0),
    "ventes.credit":                  (1, 1, 0, 0),
    "ventes.annuler":                 (1, 0, 0, 0),
    "remboursements.enregistrer":     (1, 1, 0, 0),
    "receptions.enregistrer":         (1, 0, 1, 0),
    "stock.ajuster":                  (1, 0, 1, 0),
    "inventaires.compter":            (1, 0, 1, 0),
    "inventaires.valider":            (1, 0, 0, 0),
    "fournisseurs.gerer":             (1, 0, 1, 0),
    "depenses.enregistrer":           (1, 0, 0, 0),
    "caisse.cloturer":                (1, 1, 0, 0),
    "rapports.consulter":             (1, 0, 0, 1),
    "exports.generer":                (1, 0, 0, 1),
    "audit.consulter":                (1, 0, 0, 1),
}
# fmt: on
ROLES = [Role.GERANT, Role.CAISSIER, Role.MAGASINIER, Role.COMPTABLE]


def test_la_matrice_couvre_exactement_les_actions_documentees():
    assert set(PERMISSIONS_PAR_ACTION) == set(MATRICE_ATTENDUE)


@pytest.mark.parametrize("action", sorted(MATRICE_ATTENDUE))
@pytest.mark.parametrize("indice_role", range(4))
def test_matrice(action, indice_role):
    role = ROLES[indice_role]
    assert role_autorise(role, action) is bool(MATRICE_ATTENDUE[action][indice_role])


def test_action_inconnue():
    with pytest.raises(KeyError):
        role_autorise(Role.GERANT, "ventes.inventer")


@pytest.mark.parametrize("role", ROLES)
def test_moi_renvoie_les_permissions_du_role(role, creer_boutique, ajouter_membre, client_de):
    boutique, gerant = creer_boutique()
    membre = gerant if role == Role.GERANT else ajouter_membre(boutique, role)
    r = client_de(membre).get("/api/v1/moi")
    assert r.status_code == 200
    assert r.data["membre"]["role"] == role
    assert r.data["permissions"] == permissions_du_role(role)


@pytest.mark.parametrize("role", [Role.CAISSIER, Role.MAGASINIER, Role.COMPTABLE])
def test_seul_le_gerant_gere_les_employes_et_la_boutique(
    role, creer_boutique, ajouter_membre, client_de
):
    boutique, gerant = creer_boutique()
    client = client_de(ajouter_membre(boutique, role))
    for reponse in (
        client.get("/api/v1/membres"),
        client.post(
            "/api/v1/membres",
            {
                "telephone": "70000000",
                "nom_complet": "X",
                "role": "caissier",
                "mot_de_passe_provisoire": "Xy-12345678",
            },
            format="json",
        ),
        client.patch(f"/api/v1/membres/{gerant.id}", {"actif": False}, format="json"),
        client.patch("/api/v1/boutique", {"nom": "Piratée"}, format="json"),
    ):
        assert reponse.status_code == 403
        assert reponse.data["code"] == "permission_refusee"
    # La lecture de la boutique reste ouverte à tout membre.
    assert client.get("/api/v1/boutique").status_code == 200


def test_jeton_utilisateur_sans_boutique_ne_donne_acces_a_aucune_donnee(api, creer_utilisateur):
    from boutiques.jetons import jetons_utilisateur

    api.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons_utilisateur(creer_utilisateur())['acces']}")
    assert api.get("/api/v1/boutique").status_code == 403
    assert api.get("/api/v1/membres").status_code == 403
    r = api.get("/api/v1/moi")
    assert r.status_code == 200 and r.data["boutique"] is None and r.data["permissions"] == []


def test_sans_jeton(api):
    r = api.get("/api/v1/moi")
    assert r.status_code == 401
    assert r.data["code"] == "non_authentifie"
