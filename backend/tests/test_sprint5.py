"""Sprint 5 : clôture de caisse, tableau de bord, rapports, exports, journal d'audit, espace
plateforme, mesure de l'usage."""

import uuid
from datetime import timedelta

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from audit.models import JournalAudit
from boutiques.jetons import jetons_utilisateur
from boutiques.models import Boutique
from comptes.models import Utilisateur
from finance.models import ClotureCaisse
from plateforme.models import Abonnement, EvenementUsage
from plateforme.services import envoyer_rappels_fin_essai
from plateforme.usage import pseudonyme
from tests.test_sprint3 import op
from tests.test_sprint4 import ajustement, b4, remboursement  # noqa: F401 (fixture)
from tests.test_sync import vente
from tiers.models import Client

pytestmark = pytest.mark.django_db


def maintenant(operation, decalage=timedelta()):
    """Les opérations des tests précédents sont datées de 2027 ; la caisse refuse un jour futur."""
    operation["occurred_at"] = (timezone.now() - decalage).isoformat()
    return operation


def jour():
    return timezone.localdate().isoformat()


def especes(montant):
    return [{"reglement_id": str(uuid.uuid4()), "mode": "especes", "montant": montant}]


def depense(montant, categorie="transport", date=None):
    return {
        "id": str(uuid.uuid4()),
        "categorie": categorie,
        "montant": montant,
        "date": date or jour(),
        "note": "",
        "archive": False,
    }


@pytest.fixture
def journee(b4):  # noqa: F811 (fixture importée)
    """Une journée type : 2 ventes en espèces, 1 en mobile money, 1 à crédit, 1 annulée,
    un remboursement en espèces et une dépense."""
    client = Client.objects.create(boutique=b4.boutique, nom="Awa", plafond_credit=50000)
    v1 = maintenant(vente(b4.caissier, [(b4.lait, "2", 600)], numero=1))  # 1200 espèces
    v2 = maintenant(vente(b4.caissier, [(b4.eau, "3", 300)], numero=2))  # 900 espèces
    v3 = maintenant(
        vente(
            b4.caissier,
            [(b4.eau, "2", 300)],
            numero=3,
            reglements=[
                {"reglement_id": str(uuid.uuid4()), "mode": "mobile_money_declare", "montant": 600}
            ],
        )
    )
    v4 = maintenant(
        vente(
            b4.caissier,
            [(b4.lait, "5", 600)],
            numero=4,
            reglements=especes(1000),
            client_id=str(client.pk),
            montant_credit=2000,
        )
    )
    v5 = maintenant(vente(b4.caissier, [(b4.lait, "1", 600)], numero=5))  # annulée ensuite
    resultats = b4.pousser(v1, v2, v3, v4, v5)
    assert all(r["statut"] == "appliquee" for r in resultats), resultats
    (r,) = b4.pousser(
        maintenant(
            op(
                b4.gerant,
                "vente.annuler",
                {"vente_id": v5["payload"]["vente_id"], "motif": "Erreur"},
            )
        ),
        membre=b4.gerant,
    )
    assert r["statut"] == "appliquee", r
    (r,) = b4.pousser(
        maintenant(op(b4.caissier, "remboursement.enregistrer", remboursement(client, 500)))
    )
    assert r["statut"] == "appliquee", r
    (r,) = b4.pousser(
        maintenant(op(b4.gerant, "depense.enregistrer", depense(700))), membre=b4.gerant
    )
    assert r["statut"] == "appliquee", r
    b4.client = client
    return b4


# --- SP-53 Caisse --------------------------------------------------------------------------


def test_calcul_de_caisse_du_jour(journee, client_de):
    r = client_de(journee.caissier).get(f"/api/v1/caisse/{jour()}")
    assert r.status_code == 200, r.data
    d = r.data
    assert d["ventes_nombre"] == 4 and d["ventes_annulees"] == 1
    assert d["ventes_comptant"] == 1200 + 900 + 1000
    assert d["ventes_mobile_money"] == 600 and d["ventes_credit"] == 2000
    assert d["remboursements_recus"] == 500 and d["depenses"] == 700
    assert d["solde_theorique"] == 3100 + 500 - 700
    assert d["cloture"] is None
    assert "estimation" in d["avertissement"].lower()


def test_cloture_par_synchro_puis_remplacement(journee, client_de):
    (r,) = journee.pousser(
        maintenant(
            op(journee.caissier, "caisse.cloturer", {"jour": jour(), "montant_compte": 2800})
        )
    )
    assert r["statut"] == "appliquee", r
    assert r["resultat"]["ecart"] == -100
    c = ClotureCaisse.objects.get(boutique=journee.boutique)
    assert (c.solde_theorique, c.montant_compte, c.ecart) == (2900, 2800, -100)

    # Une vente arrive après la clôture (téléphone resté hors ligne) : le calcul le signale.
    journee.pousser(maintenant(vente(journee.caissier, [(journee.eau, "1", 300)], numero=9)))
    d = client_de(journee.gerant).get(f"/api/v1/caisse/{jour()}").data
    assert d["solde_theorique"] == 3200 and d["modifie_depuis_cloture"] is True

    r = client_de(journee.gerant).post(
        f"/api/v1/caisse/{jour()}/cloture", {"montant_compte": 3200, "note": "Recompté"}
    )
    assert r.status_code == 200, r.data
    assert r.data["cloture"]["ecart"] == 0 and r.data["cloture"]["version"] == 2
    assert r.data["modifie_depuis_cloture"] is False
    assert ClotureCaisse.objects.filter(boutique=journee.boutique).count() == 1
    remplacee = JournalAudit.objects.get(action="caisse.cloture_remplacee")
    assert remplacee.avant["montant_compte"] == 2800
    assert JournalAudit.objects.filter(action="caisse.cloturee").count() == 2


def test_cloture_refusee_au_magasinier_et_pour_un_jour_futur(journee, client_de):
    r = client_de(journee.magasinier).get(f"/api/v1/caisse/{jour()}")
    assert r.status_code == 403
    demain = (timezone.localdate() + timedelta(days=2)).isoformat()
    r = client_de(journee.gerant).post(f"/api/v1/caisse/{demain}/cloture", {"montant_compte": 0})
    assert r.status_code == 400 and r.data["code"] == "jour_futur"
    r = client_de(journee.gerant).get("/api/v1/caisse/13-12-2026")
    assert r.data["code"] == "date_invalide"


# --- SP-70 à SP-72 Rapports ----------------------------------------------------------------


def test_tableau_de_bord(journee, client_de):
    r = client_de(journee.gerant).get("/api/v1/rapports/tableau-de-bord")
    assert r.status_code == 200, r.data
    j = r.data["aujourd_hui"]
    assert j["ventes_nombre"] == 4 and j["ventes_total"] == 1200 + 900 + 600 + 3000
    # Marge : lait (600 − 400) × 7, eau (300 − 200) × 5 ; dépenses 700.
    assert j["marge_brute"] == 200 * 7 + 100 * 5
    assert j["benefice_estime"] == 1900 - 700
    assert r.data["hier"]["ventes_nombre"] == 0
    assert len(r.data["sept_jours"]) == 7 and r.data["sept_jours"][-1]["total"] == 5700
    assert r.data["stock"]["sous_seuil"] == 1
    assert r.data["stock"]["alertes"][0]["nom"] == journee.lait.nom
    assert r.data["dettes"] == {"total": 1500, "debiteurs": 1}
    assert r.data["caisse"]["cloturee"] is False
    assert r.data["top_produits"][0]["nom"] == journee.lait.nom


def test_rapports_reserves_au_gerant_et_au_comptable(journee, client_de):
    assert client_de(journee.comptable).get("/api/v1/rapports/ventes").status_code == 200
    for membre in (journee.caissier, journee.magasinier):
        assert client_de(membre).get("/api/v1/rapports/tableau-de-bord").status_code == 403


def test_ventes_par_periode_et_par_pas(journee, client_de):
    du = (timezone.localdate() - timedelta(days=40)).isoformat()
    api = client_de(journee.comptable)
    jours = api.get(f"/api/v1/rapports/ventes?du={du}&au={jour()}").data
    assert len(jours["series"]) == 41 and jours["series"][-1]["nombre"] == 4
    assert sum(s["total"] for s in jours["series"]) == jours["totaux"]["ventes_total"] == 5700
    mois = api.get(f"/api/v1/rapports/ventes?du={du}&au={jour()}&pas=mois").data
    assert all(s["periode"].endswith("-01") for s in mois["series"])
    assert sum(s["total"] for s in mois["series"]) == 5700
    semaines = api.get(f"/api/v1/rapports/ventes?du={du}&au={jour()}&pas=semaine").data
    assert sum(s["nombre"] for s in semaines["series"]) == 4
    assert api.get("/api/v1/rapports/ventes?pas=annee").data["code"] == "pas_invalide"
    r = api.get(f"/api/v1/rapports/ventes?du={jour()}&au=2020-01-01")
    assert r.data["code"] == "periode_invalide"
    assert api.get("/api/v1/rapports/ventes?du=2020-01-01").data["code"] == "periode_trop_longue"


def test_top_produits_et_marges(journee, client_de):
    api = client_de(journee.gerant)
    top = api.get("/api/v1/rapports/top-produits").data
    assert [p["nom"] for p in top["par_quantite"]] == [journee.lait.nom, journee.eau.nom]
    assert top["par_quantite"][0]["quantite"] == "7.000"
    assert top["par_montant"][0]["montant"] == 4200
    m = api.get("/api/v1/rapports/marges").data
    lait = next(p for p in m["produits"] if p["nom"] == journee.lait.nom)
    assert (lait["montant"], lait["cout"], lait["marge"], lait["taux"]) == (4200, 2800, 1400, 33.3)
    assert m["totaux"]["benefice_estime"] == 1200


# --- SP-73 Exports -------------------------------------------------------------------------


def test_export_csv_des_ventes(journee, client_de):
    r = client_de(journee.comptable).get(f"/api/v1/exports/ventes.csv?du={jour()}&au={jour()}")
    assert r.status_code == 200
    assert r["Content-Type"].startswith("text/csv")
    assert "attachment" in r["Content-Disposition"]
    texte = r.content.decode("utf-8")
    assert texte.startswith("﻿Date;Numéro;Caissier")
    lignes = texte.strip().split("\r\n")
    assert len(lignes) == 1 + 5 + 2  # entête, 5 ventes (annulée comprise), ligne vide, mention
    assert "Annulée" in texte
    assert lignes[-1] == "Estimation de gestion, pas une comptabilité certifiée."
    entree = JournalAudit.objects.get(action="export.genere")
    assert entree.apres["jeu"] == "ventes" and entree.membre == journee.comptable


def test_exports_pdf_et_stock_et_depenses(journee, client_de):
    api = client_de(journee.gerant)
    for jeu in ("ventes", "stock", "depenses"):
        r = api.get(f"/api/v1/exports/{jeu}.pdf")
        assert r.status_code == 200, jeu
        assert r["Content-Type"] == "application/pdf"
        assert r.content.startswith(b"%PDF")
    stock = api.get("/api/v1/exports/stock.csv").content.decode()
    assert journee.lait.nom in stock and "Valeur totale" in stock
    depenses = api.get("/api/v1/exports/depenses.csv").content.decode()
    assert "Transport;700" in depenses
    assert client_de(journee.caissier).get("/api/v1/exports/ventes.csv").status_code == 403
    assert api.get("/api/v1/exports/clients.csv").status_code == 404


# --- SP-80, SP-81 Journal d'audit ----------------------------------------------------------


def test_journal_d_audit_filtre(journee, client_de):
    journee.pousser(
        maintenant(op(journee.magasinier, "stock.ajuster", ajustement(journee.eau, "-2"))),
        membre=journee.magasinier,
    )
    api = client_de(journee.gerant)
    tout = api.get("/api/v1/audit").data
    actions = {e["action"] for e in tout["resultats"]}
    assert {"vente.annulee", "stock.ajuste"} <= actions
    ajuste = api.get("/api/v1/audit?action=stock.ajuste").data["resultats"]
    assert len(ajuste) == 1
    assert ajuste[0]["auteur"] == journee.magasinier.utilisateur.nom_complet
    assert ajuste[0]["libelle"] == "Stock ajusté"
    assert (ajuste[0]["avant"]["quantite"], ajuste[0]["apres"]["quantite"]) == ("19.000", "17.000")
    assert ajuste[0]["appareil_id"] is not None
    par_prefixe = api.get("/api/v1/audit?action=vente.").data["resultats"]
    assert {e["action"] for e in par_prefixe} == {"vente.annulee"}
    du_gerant = api.get(f"/api/v1/audit?membre={journee.gerant.pk}").data["resultats"]
    assert all(e["membre"] == journee.gerant.pk for e in du_gerant) and du_gerant
    assert api.get("/api/v1/audit?au=2020-01-01").data["total"] == 0
    assert api.get(f"/api/v1/audit?du={jour()}&au={jour()}").data["total"] == tout["total"]
    liste = api.get("/api/v1/audit/actions").data
    assert {"action": "stock.ajuste", "libelle": "Stock ajusté"} in liste
    noms = {m["nom"] for m in api.get("/api/v1/audit/membres").data}
    assert journee.magasinier.utilisateur.nom_complet in noms
    assert client_de(journee.comptable).get("/api/v1/audit").status_code == 200
    assert client_de(journee.caissier).get("/api/v1/audit").status_code == 403


# --- SP-90 à SP-92 Plateforme --------------------------------------------------------------


@pytest.fixture
def admin(creer_utilisateur):
    u = creer_utilisateur(nom="Admin plateforme")
    Utilisateur.objects.filter(pk=u.pk).update(est_admin_plateforme=True, mfa_active=True)
    u.refresh_from_db()
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons_utilisateur(u)['acces']}")
    client.utilisateur = u
    return client


def test_plateforme_reservee_aux_admins_avec_mfa(journee, client_de, creer_utilisateur):
    assert client_de(journee.gerant).get("/api/v1/plateforme/boutiques").status_code == 403
    u = creer_utilisateur()
    Utilisateur.objects.filter(pk=u.pk).update(est_admin_plateforme=True)  # MFA pas encore active
    c = APIClient()
    c.credentials(HTTP_AUTHORIZATION=f"Bearer {jetons_utilisateur(u)['acces']}")
    assert c.get("/api/v1/plateforme/boutiques").status_code == 403


def test_etat_des_boutiques(journee, admin, creer_boutique):
    creer_boutique("Autre boutique")
    r = admin.get("/api/v1/plateforme/boutiques")
    assert r.status_code == 200, r.data
    b = next(x for x in r.data["resultats"] if x["id"] == str(journee.boutique.pk))
    assert b["membres_actifs"] == 4
    assert b["ventes_7j"] == {"nombre": 4, "total": 5700}
    assert b["derniere_synchro"] is not None
    assert b["gerant"]["telephone"] == journee.gerant.utilisateur.telephone
    assert len(admin.get("/api/v1/plateforme/boutiques?q=Autre").data["resultats"]) == 1
    detail = admin.get(f"/api/v1/plateforme/boutiques/{journee.boutique.pk}").data
    assert len(detail["membres"]) == 4 and detail["appareils"]


def test_suspension_et_reactivation(journee, admin, client_de):
    url = f"/api/v1/plateforme/boutiques/{journee.boutique.pk}"
    assert admin.post(f"{url}/suspension", {}).data["code"] == "motif_obligatoire"
    r = admin.post(f"{url}/suspension", {"motif": "Impayé"})
    assert r.status_code == 200 and r.data["statut"] == "suspendue"
    r = client_de(journee.caissier).get("/api/v1/produits")
    assert r.status_code == 401 and r.data["code"] == "boutique_suspendue"
    entree = JournalAudit.objects.get(action="plateforme.boutique_suspendue")
    assert entree.membre is None and entree.apres["admin"] == "Admin plateforme"
    assert admin.post(f"{url}/suspension", {"motif": "Encore"}).status_code == 409
    assert admin.post(f"{url}/reactivation").data["statut"] == "essai"
    assert client_de(journee.caissier).get("/api/v1/produits").status_code == 200
    assert JournalAudit.objects.filter(action="plateforme.boutique_reactivee").exists()


def test_reinitialisation_de_l_acces_du_gerant(journee, admin, api):
    from conftest import MOT_DE_PASSE

    telephone = journee.gerant.utilisateur.telephone
    connexion = api.post(
        "/api/v1/auth/connexion", {"telephone": telephone, "mot_de_passe": MOT_DE_PASSE}
    )
    rafraichissement = connexion.data["jetons"]["rafraichissement"]
    r = admin.post(f"/api/v1/plateforme/boutiques/{journee.boutique.pk}/reinitialisation-gerant")
    assert r.status_code == 200, r.data
    assert r["Cache-Control"] == "no-store"
    provisoire = r.data["mot_de_passe_provisoire"]
    assert len(provisoire) == 10 and r.data["telephone"] == telephone
    ancien = api.post(
        "/api/v1/auth/connexion", {"telephone": telephone, "mot_de_passe": MOT_DE_PASSE}
    )
    assert ancien.status_code == 401
    nouveau = api.post(
        "/api/v1/auth/connexion", {"telephone": telephone, "mot_de_passe": provisoire}
    )
    assert nouveau.status_code == 200
    assert nouveau.data["utilisateur"]["doit_changer_mot_de_passe"] is True
    assert nouveau.data["utilisateur"]["est_admin_plateforme"] is False
    r = api.post("/api/v1/auth/rafraichir", {"rafraichissement": rafraichissement})
    assert r.status_code == 401
    entree = JournalAudit.objects.get(action="plateforme.acces_gerant_reinitialise")
    assert provisoire not in str(entree.apres)


def test_abonnement_saisi_a_la_main(journee, admin):
    url = f"/api/v1/plateforme/boutiques/{journee.boutique.pk}/abonnement"
    assert admin.patch(url, {}, format="json").data["code"] == "rien_a_modifier"
    r = admin.patch(
        url, {"statut": "payant", "formule": "Mensuelle", "fin": "2027-06-30"}, format="json"
    )
    assert r.status_code == 200, r.data
    assert r.data["statut"] == "active" and r.data["abonnement"]["formule"] == "Mensuelle"
    entree = JournalAudit.objects.get(action="plateforme.abonnement_modifie")
    assert entree.avant["statut"] == "essai" and entree.apres["statut"] == "payant"
    r = admin.patch(url, {"statut": "essai", "fin_essai": "2027-01-15"}, format="json")
    assert r.data["statut"] == "essai" and str(r.data["fin_essai"]) == "2027-01-15"


def test_rappel_sept_jours_avant_la_fin_d_essai(journee, creer_boutique, caplog):
    aujourd_hui = timezone.localdate()
    Boutique.objects.filter(pk=journee.boutique.pk).update(
        statut="essai", fin_essai=aujourd_hui + timedelta(days=5)
    )
    loin, _ = creer_boutique("Loin")
    Boutique.objects.filter(pk=loin.pk).update(fin_essai=aujourd_hui + timedelta(days=20))
    envoyes = envoyer_rappels_fin_essai(aujourd_hui)
    assert [b.pk for b in envoyes] == [journee.boutique.pk]
    assert "5 jour(s)" in caplog.text
    assert envoyer_rappels_fin_essai(aujourd_hui) == []  # une seule fois
    abonnement = Abonnement.objects.get(boutique=journee.boutique)
    assert abonnement.rappel_essai_pour == aujourd_hui + timedelta(days=5)


def test_comptes_en_attente_et_activation(admin, creer_utilisateur):
    u = creer_utilisateur(verifie=False, nom="Nouveau gérant")
    liste = admin.get("/api/v1/plateforme/comptes-en-attente").data
    assert [c["id"] for c in liste] == [str(u.pk)]
    r = admin.post(f"/api/v1/plateforme/comptes/{u.pk}/activation")
    assert r.status_code == 200
    u.refresh_from_db()
    assert u.est_verifie
    assert admin.post(f"/api/v1/plateforme/comptes/{u.pk}/activation").status_code == 409


# --- SP-100 Mesure de l'usage --------------------------------------------------------------


def test_usage_compte_et_indicateurs(journee, admin):
    compteurs = dict(
        EvenementUsage.objects.filter(boutique=journee.boutique).values_list("type", "valeur")
    )
    assert compteurs["ventes"] == 5 and compteurs["synchro"] == 4
    assert compteurs["operations"] == 5 + 1 + 1 + 1
    journee.pousser(
        maintenant(op(journee.caissier, "stock.ajuster", ajustement(journee.eau, "-1")))
    )
    assert EvenementUsage.objects.get(boutique=journee.boutique, type="rejets").valeur == 1

    i = admin.get("/api/v1/plateforme/indicateurs").data
    assert i["activation"]["activees"] == 1 and i["actives_7j"] == 1
    assert i["jours_actifs_30j"]["par_boutique"][0]["boutique"] == pseudonyme(journee.boutique.pk)
    assert i["par_jour"][-1]["ventes"] == 5 and i["erreurs_synchro_30j"] == 1
    assert i["retention_30j"]["eligibles"] == 0

    csv = admin.get("/api/v1/plateforme/evenements.csv").content.decode()
    assert pseudonyme(journee.boutique.pk) in csv
    assert str(journee.boutique.pk) not in csv and journee.boutique.nom not in csv
