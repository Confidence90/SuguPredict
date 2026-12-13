"""SP-12, SP-15 — Ajout, rôle et désactivation des employés."""

import pytest

from boutiques.models import Boutique, Membre
from comptes.models import Utilisateur

pytestmark = pytest.mark.django_db


def ajouter(client, telephone, role="caissier", mdp="Provisoire-2027"):
    corps = {"telephone": telephone, "nom_complet": "Employé", "role": role}
    if mdp:
        corps["mot_de_passe_provisoire"] = mdp
    return client.post("/api/v1/membres", corps, format="json")


def test_ajout_d_employes_avec_prefixes_de_recu(creer_boutique, client_de):
    _, gerant = creer_boutique()
    client = client_de(gerant)
    r1 = ajouter(client, "70000001")
    r2 = ajouter(client, "70000002")
    r3 = ajouter(client, "70000003", role="magasinier")
    assert [r.status_code for r in (r1, r2, r3)] == [201, 201, 201]
    assert [r.data["prefixe_recu"] for r in (r1, r2, r3)] == ["C1", "C2", "M1"]
    u = Utilisateur.objects.get(telephone="+22370000001")
    assert u.est_verifie and u.doit_changer_mot_de_passe


def test_une_personne_existante_rejoint_sans_changer_son_mot_de_passe(
    creer_boutique, client_de, creer_utilisateur
):
    _, gerant = creer_boutique()
    existant = creer_utilisateur(telephone="+22370000009")
    ancien_hash = existant.password
    r = ajouter(client_de(gerant), "70000009", mdp=None)
    assert r.status_code == 201
    existant.refresh_from_db()
    assert existant.password == ancien_hash


def test_mot_de_passe_obligatoire_pour_une_nouvelle_personne(creer_boutique, client_de):
    _, gerant = creer_boutique()
    r = ajouter(client_de(gerant), "70000004", mdp=None)
    assert r.status_code == 400
    assert "mot_de_passe_provisoire" in r.data["champs"]


def test_pas_de_double_adhesion(creer_boutique, client_de):
    _, gerant = creer_boutique()
    client = client_de(gerant)
    ajouter(client, "70000005")
    r = ajouter(client, "70000005", mdp=None)
    assert r.status_code == 409
    assert r.data["code"] == "deja_membre"


def test_desactivation_coupe_l_acces_immediatement(creer_boutique, ajouter_membre, client_de):
    boutique, gerant = creer_boutique()
    caissier = ajouter_membre(boutique, "caissier")
    client_caissier = client_de(caissier)
    assert client_caissier.get("/api/v1/moi").status_code == 200

    r = client_de(gerant).patch(f"/api/v1/membres/{caissier.id}", {"actif": False}, format="json")
    assert r.status_code == 200
    assert r.data["actif"] is False and r.data["desactive_le"]

    r = client_caissier.get("/api/v1/moi")
    assert r.status_code == 401
    assert r.data["code"] == "membre_inactif"


def test_le_dernier_gerant_ne_peut_pas_etre_retire(creer_boutique, ajouter_membre, client_de):
    boutique, gerant = creer_boutique()
    client = client_de(gerant)
    for corps in ({"actif": False}, {"role": "caissier"}):
        r = client.patch(f"/api/v1/membres/{gerant.id}", corps, format="json")
        assert r.status_code == 409
        assert r.data["code"] == "dernier_gerant"

    second = ajouter_membre(boutique, "gerant")
    r = client.patch(f"/api/v1/membres/{second.id}", {"actif": False}, format="json")
    assert r.status_code == 200


def test_changement_de_role(creer_boutique, ajouter_membre, client_de):
    boutique, gerant = creer_boutique()
    caissier = ajouter_membre(boutique, "caissier")
    r = client_de(gerant).patch(
        f"/api/v1/membres/{caissier.id}", {"role": "magasinier"}, format="json"
    )
    assert r.status_code == 200
    caissier.refresh_from_db()
    assert caissier.role == "magasinier"
    assert caissier.prefixe_recu == "C1"  # le préfixe ne change pas : les reçus restent uniques


def test_boutique_suspendue_bloque_ses_membres(creer_boutique, client_de):
    boutique, gerant = creer_boutique()
    Boutique.objects.filter(pk=boutique.pk).update(statut=Boutique.Statut.SUSPENDUE)
    r = client_de(gerant).get("/api/v1/moi")
    assert r.status_code == 401
    assert r.data["code"] == "boutique_suspendue"


def test_plafond_de_remise_borne(creer_boutique, client_de):
    _, gerant = creer_boutique()
    r = client_de(gerant).patch("/api/v1/boutique", {"plafond_remise_pct": 150}, format="json")
    assert r.status_code == 400
    r = client_de(gerant).patch("/api/v1/boutique", {"plafond_remise_pct": 10}, format="json")
    assert r.status_code == 200 and r.data["plafond_remise_pct"] == 10
    assert Membre.objects.count() == 1
