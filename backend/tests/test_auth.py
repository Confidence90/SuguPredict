"""SP-10 — Inscription, vérification, connexion, choix de boutique, rafraîchissement."""

import logging
import re

import pytest

from comptes import sms
from comptes.models import CodeVerification, Utilisateur
from conftest import MOT_DE_PASSE

pytestmark = pytest.mark.django_db


def inscrire(api, telephone="76 12 34 56"):
    return api.post(
        "/api/v1/auth/inscription",
        {"telephone": telephone, "nom_complet": "Awa Traoré", "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )


def code_dans_journaux(caplog):
    messages = [r.getMessage() for r in caplog.records if r.name == "sugupredict.sms"]
    # Le numéro de téléphone n'apparaît jamais dans le journal.
    assert not any("+223" in m or "76123456" in m for m in messages)
    destinataire, texte = sms.boite_envoi[-1]
    assert destinataire == "+22376123456"
    code = re.search(r"(\d{6})$", texte).group(1)
    assert messages[-1].endswith(code)
    return code


def test_parcours_complet_inscription_verification_boutique(api, caplog):
    caplog.set_level(logging.WARNING, logger="sugupredict.sms")
    r = inscrire(api)
    assert r.status_code == 201
    assert r.data["statut"] == "code_envoye"
    assert r.data["utilisateur"]["telephone"] == "+22376123456"
    assert r.data["utilisateur"]["est_verifie"] is False

    r = api.post(
        "/api/v1/auth/verification",
        {"telephone": "+22376123456", "code": code_dans_journaux(caplog)},
        format="json",
    )
    assert r.status_code == 200, r.data
    acces = r.data["jetons"]["acces"]

    api.credentials(HTTP_AUTHORIZATION=f"Bearer {acces}")
    r = api.post(
        "/api/v1/boutiques",
        {"nom": "Alimentation Awa", "adresse": "Bamako, ACI 2000"},
        format="json",
    )
    assert r.status_code == 201, r.data
    assert r.data["boutique"]["devise"] == "XOF"
    assert r.data["boutique"]["fuseau"] == "Africa/Bamako"
    assert r.data["boutique"]["statut"] == "essai"
    assert r.data["membre"]["role"] == "gerant"
    assert r.data["membre"]["prefixe_recu"] == "G1"

    api.credentials(HTTP_AUTHORIZATION=f"Bearer {r.data['jetons']['acces']}")
    r = api.get("/api/v1/moi")
    assert r.status_code == 200
    assert r.data["boutique"]["nom"] == "Alimentation Awa"
    assert "membres.gerer" in r.data["permissions"]


def test_sans_fournisseur_sms_le_compte_attend_une_activation(api, settings):
    settings.SMS_BACKEND = "aucun"
    r = inscrire(api)
    assert r.status_code == 201
    assert r.data["statut"] == "en_attente_activation"
    assert not CodeVerification.objects.exists()


def test_numero_deja_verifie_refuse(api, creer_utilisateur):
    creer_utilisateur(telephone="+22376123456")
    r = inscrire(api)
    assert r.status_code == 400
    assert r.data["code"] == "telephone_deja_utilise"


def test_telephone_invalide(api):
    r = inscrire(api, telephone="12")
    assert r.status_code == 400
    assert r.data["code"] == "donnees_invalides"
    assert "telephone" in r.data["champs"]


def test_mot_de_passe_trop_faible(api):
    r = api.post(
        "/api/v1/auth/inscription",
        {"telephone": "76123456", "nom_complet": "Awa", "mot_de_passe": "1234"},
        format="json",
    )
    assert r.status_code == 400
    assert "mot_de_passe" in r.data["champs"]


def test_mauvais_code_compte_un_essai_et_bloque_apres_cinq(api, caplog):
    caplog.set_level(logging.WARNING, logger="sugupredict.sms")
    inscrire(api)
    bon = code_dans_journaux(caplog)
    faux = "000000" if bon != "000000" else "111111"
    for _ in range(5):
        r = api.post(
            "/api/v1/auth/verification", {"telephone": "76123456", "code": faux}, format="json"
        )
        assert r.status_code == 400
        assert r.data["code"] == "code_invalide"
    assert CodeVerification.objects.get().essais == 5
    # Même le bon code est refusé une fois les essais épuisés.
    r = api.post("/api/v1/auth/verification", {"telephone": "76123456", "code": bon}, format="json")
    assert r.status_code == 400
    assert not Utilisateur.objects.get().est_verifie


def test_connexion_renvoie_les_boutiques_actives(api, creer_boutique):
    boutique, gerant = creer_boutique()
    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": gerant.utilisateur.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    assert r.status_code == 200
    assert [b["boutique_id"] for b in r.data["boutiques"]] == [str(boutique.id)]


def test_connexion_refusee_mauvais_mot_de_passe_ou_numero_inconnu(api, creer_utilisateur):
    u = creer_utilisateur()
    for telephone in (u.telephone, "+22399999999"):
        r = api.post(
            "/api/v1/auth/connexion",
            {"telephone": telephone, "mot_de_passe": "mauvais-mdp"},
            format="json",
        )
        assert r.status_code == 401
        assert r.data["code"] == "identifiants_invalides"


def test_connexion_compte_non_verifie(api, creer_utilisateur):
    u = creer_utilisateur(verifie=False)
    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": u.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    assert r.status_code == 403
    assert r.data["code"] == "compte_non_verifie"


def test_limitation_cinq_essais_par_quinze_minutes(api, creer_utilisateur):
    u = creer_utilisateur()
    for _ in range(5):
        api.post(
            "/api/v1/auth/connexion", {"telephone": u.telephone, "mot_de_passe": "x"}, format="json"
        )
    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": u.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    assert r.status_code == 429
    assert r.data["code"] == "trop_de_tentatives"


def test_choix_d_une_boutique_dont_on_n_est_pas_membre(api, creer_boutique, creer_utilisateur):
    boutique, _ = creer_boutique()
    autre = creer_utilisateur()
    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": autre.telephone, "mot_de_passe": MOT_DE_PASSE},
        format="json",
    )
    api.credentials(HTTP_AUTHORIZATION=f"Bearer {r.data['jetons']['acces']}")
    r = api.post("/api/v1/auth/boutique", {"boutique_id": str(boutique.id)}, format="json")
    assert r.status_code == 404


def test_rafraichissement_refuse_apres_desactivation(api, creer_boutique, ajouter_membre):
    from boutiques.jetons import jetons_membre

    boutique, _ = creer_boutique()
    caissier = ajouter_membre(boutique, "caissier")
    jetons = jetons_membre(caissier)

    r = api.post(
        "/api/v1/auth/rafraichir", {"rafraichissement": jetons["rafraichissement"]}, format="json"
    )
    assert r.status_code == 200 and r.data["acces"]

    caissier.actif = False
    caissier.save()
    r = api.post(
        "/api/v1/auth/rafraichir", {"rafraichissement": jetons["rafraichissement"]}, format="json"
    )
    assert r.status_code == 401
    assert r.data["code"] == "membre_inactif"


def test_deconnexion_revoque_le_jeton_de_rafraichissement(api, creer_boutique):
    from boutiques.jetons import jetons_membre

    _, gerant = creer_boutique()
    jetons = jetons_membre(gerant)
    api.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons['acces']}")
    r = api.post(
        "/api/v1/auth/deconnexion", {"rafraichissement": jetons["rafraichissement"]}, format="json"
    )
    assert r.status_code == 204
    r = api.post(
        "/api/v1/auth/rafraichir", {"rafraichissement": jetons["rafraichissement"]}, format="json"
    )
    assert r.status_code == 401


def test_mot_de_passe_provisoire_puis_changement(api, client_de, creer_boutique):
    _, gerant = creer_boutique()
    r = client_de(gerant).post(
        "/api/v1/membres",
        {
            "telephone": "65 00 11 22",
            "nom_complet": "Moussa Keïta",
            "role": "caissier",
            "mot_de_passe_provisoire": "Provisoire-2027",
        },
        format="json",
    )
    assert r.status_code == 201, r.data

    r = api.post(
        "/api/v1/auth/connexion",
        {"telephone": "65001122", "mot_de_passe": "Provisoire-2027"},
        format="json",
    )
    assert r.status_code == 200
    assert r.data["utilisateur"]["doit_changer_mot_de_passe"] is True

    api.credentials(HTTP_AUTHORIZATION=f"Bearer {r.data['jetons']['acces']}")
    r = api.post(
        "/api/v1/auth/mot-de-passe",
        {"ancien_mot_de_passe": "Provisoire-2027", "nouveau_mot_de_passe": "Moussa-Sugu-77"},
        format="json",
    )
    assert r.status_code == 200
    assert not Utilisateur.objects.get(telephone="+22365001122").doit_changer_mot_de_passe
