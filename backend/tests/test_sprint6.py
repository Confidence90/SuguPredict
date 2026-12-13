"""Sprint 6 : prévision de réapprovisionnement, relance des boutiques inactives, import CSV
du catalogue (SP-23)."""

import uuid
from datetime import timedelta
from decimal import Decimal

import pytest
from django.core.files.uploadedfile import SimpleUploadedFile
from django.utils import timezone

from audit.models import JournalAudit
from boutiques.models import Boutique
from catalogue.models import Categorie, Produit
from rapports.previsions import reapprovisionnement
from stock.models import LigneReception, Reception
from tests.test_sprint4 import b4  # noqa: F401 (fixture)
from tests.test_sprint5 import admin, maintenant  # noqa: F401 (fixture)
from tests.test_sync import vente
from tiers.models import Fournisseur

pytestmark = pytest.mark.django_db


# --- Prévision de réapprovisionnement ---------------------------------------------------


@pytest.fixture
def historique(b4):  # noqa: F811
    """Lait : 1 vendu par jour pendant 7 jours (stock 10 → 3). Eau : livrée par un fournisseur
    à 5 jours, jamais vendue."""
    for i in range(7):
        b4.pousser(
            maintenant(vente(b4.caissier, [(b4.lait, "1", 600)], numero=i + 1), timedelta(days=i))
        )
    f = Fournisseur.objects.create(
        boutique=b4.boutique, nom="Grossiste Kati", delai_livraison_jours=5
    )
    r = Reception.objects.create(
        id=uuid.uuid4(),
        boutique=b4.boutique,
        fournisseur=f,
        cree_par=b4.gerant,
        occurred_at=timezone.now(),
        total=0,
    )
    LigneReception.objects.create(
        reception=r, produit=b4.eau, quantite=1, prix_achat_unitaire=200, prix_achat_moyen_apres=200
    )
    return b4


def test_prevision_calcul_explicable(historique):
    r = reapprovisionnement(historique.boutique, couverture=7)
    lait = next(p for p in r["produits"] if p["produit"] == str(historique.lait.pk))
    assert lait["quantite"] == "3.000"
    assert lait["demande_jour"] == "1.000"
    assert lait["jours_restants"] == 3.0
    assert lait["delai_jours"] == 3  # aucun fournisseur connu : 3 jours par défaut
    assert lait["a_commander"] == "7.000"  # 1 × (3 + 7) − 3
    assert lait["cout_estime"] == 7 * 400
    assert lait["statut"] == "urgent" and lait["confiance"] == "normale"

    eau = next(p for p in r["produits"] if p["produit"] == str(historique.eau.pk))
    assert eau["fournisseur"] == "Grossiste Kati" and eau["delai_jours"] == 5
    assert eau["statut"] == "suffisant" and eau["jours_restants"] is None
    assert r["produits"][0]["produit"] == str(historique.lait.pk)  # le plus urgent d'abord
    assert r["resume"]["a_commander"] == 1 and r["resume"]["cout_estime"] == 2800
    assert "Estimation" in r["avertissement"]


def test_prevision_ventes_annulees_exclues_et_rupture(historique):
    b = historique
    v = maintenant(vente(b.caissier, [(b.lait, "3", 600)], numero=50))
    b.pousser(v)  # stock 3 → 0
    r = reapprovisionnement(b.boutique)
    lait = next(p for p in r["produits"] if p["produit"] == str(b.lait.pk))
    assert lait["statut"] == "rupture"
    b.pousser(
        {
            "op_id": str(uuid.uuid4()),
            "type": "vente.annuler",
            "occurred_at": timezone.now().isoformat(),
            "membre_id": str(b.gerant.pk),
            "payload": {"vente_id": v["payload"]["vente_id"], "motif": "Erreur"},
        },
        membre=b.gerant,
    )
    lait = next(
        p for p in reapprovisionnement(b.boutique)["produits"] if p["produit"] == str(b.lait.pk)
    )
    assert lait["demande_jour"] == "1.000"


def test_prevision_unite_entiere_arrondie_au_dessus(historique):
    b = historique
    b.pousser(maintenant(vente(b.caissier, [(b.eau, "1", 300)], numero=60)))
    eau = next(
        p
        for p in reapprovisionnement(b.boutique, couverture=10)["produits"]
        if p["produit"] == str(b.eau.pk)
    )
    # Demande 0,6 × 1/7 + 0,4 × 1/7 ≈ 0,143/jour ; × 15 j = 2,14 ≤ 23 en stock : rien.
    assert eau["a_commander"] == "0.000" and eau["confiance"] == "faible"


def test_prevision_par_l_api_et_droits(historique, client_de):
    b = historique
    assert client_de(b.magasinier).get("/api/v1/rapports/reapprovisionnement").status_code == 200
    assert client_de(b.comptable).get("/api/v1/rapports/reapprovisionnement").status_code == 200
    assert client_de(b.caissier).get("/api/v1/rapports/reapprovisionnement").status_code == 403
    r = client_de(b.gerant).get("/api/v1/rapports/reapprovisionnement?couverture=0")
    assert r.status_code == 400 and r.data["code"] == "couverture_invalide"


# --- Relance des boutiques inactives -----------------------------------------------------


def test_boutiques_a_relancer(historique, admin, creer_boutique):  # noqa: F811
    endormie, _ = creer_boutique("Boutique endormie")
    neuve, _ = creer_boutique("Boutique neuve")
    Boutique.objects.filter(pk__in=[endormie.pk, historique.boutique.pk]).update(
        cree_le=timezone.now() - timedelta(days=10)
    )
    r = admin.get("/api/v1/plateforme/boutiques")
    assert r.status_code == 200, r.data
    relances = {x["id"]: x for x in r.data["a_relancer"]}
    assert str(endormie.pk) in relances and relances[str(endormie.pk)]["jours_sans_vente"] == 10
    assert str(neuve.pk) not in relances  # moins de 3 jours : laissée tranquille
    assert str(historique.boutique.pk) not in relances  # a vendu aujourd'hui
    etat = next(x for x in r.data["resultats"] if x["id"] == str(historique.boutique.pk))
    assert etat["jours_sans_vente"] == 0 and etat["derniere_vente"] is not None


# --- Import CSV du catalogue (SP-23) -----------------------------------------------------


def fichier(texte, nom="catalogue.csv", encodage="utf-8"):
    return SimpleUploadedFile(nom, texte.encode(encodage), content_type="text/csv")


CSV = """nom;categorie;unite;prix_vente;prix_achat;stock_initial;seuil_minimum;code_barres
Riz brisé 25 kg;Céréales;sac;16 000;14500;12;3;
Oignons;Légumes;kg;500;350;20,5;5;
Lait Nido 400 g;Laitier;piece;2500;;;;
Savon;Hygiène;tonneau;300;;;;
Huile;Épicerie;litre;-5;;;;
;;;;;;;
Sucre;Épicerie;Paquet;700;600;40;10;6111234567890
"""


def test_import_csv_lignes_en_erreur_listees(b4, client_de):  # noqa: F811
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import", {"fichier": fichier(CSV)}, format="multipart"
    )
    assert r.status_code == 200, r.data
    assert r.data["importes"] == 3
    motifs = {e["ligne"]: e["motif"] for e in r.data["erreurs"]}
    assert set(motifs) == {4, 5, 6}
    assert "déjà au catalogue" in motifs[4]
    assert "tonneau" in motifs[5]
    assert "négatif" in motifs[6]
    oignons = Produit.objects.get(boutique=b4.boutique, nom="Oignons")
    assert oignons.stock.quantite == Decimal("20.5") and oignons.prix_achat_moyen == 350
    riz = Produit.objects.get(boutique=b4.boutique, nom="Riz brisé 25 kg")
    assert riz.prix_vente == 16000 and riz.categorie.nom == "Céréales"
    assert Produit.objects.get(nom="Sucre").unite.code == "paquet"  # libellé accepté
    assert sorted(r.data["categories_creees"]) == ["Céréales", "Légumes", "Épicerie"]
    # La catégorie « Hygiène » de la ligne refusée n'a pas été gardée.
    assert not Categorie.objects.filter(boutique=b4.boutique, nom="Hygiène").exists()
    assert JournalAudit.objects.filter(action="catalogue.importe").count() == 1


def test_import_essai_a_blanc_ne_garde_rien(b4, client_de):  # noqa: F811
    avant = Produit.objects.count()
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import?essai=1",
        {"fichier": fichier(CSV, encodage="utf-8")},
        format="multipart",
    )
    assert r.status_code == 200 and r.data["essai"] is True and r.data["importes"] == 3
    assert Produit.objects.count() == avant
    assert not Categorie.objects.filter(nom="Céréales").exists()


def test_import_excel_virgules_et_windows_1252(b4, client_de):  # noqa: F811
    texte = "Nom,Unite,Prix_vente\nCafé Touba,paquet,1000\n"
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import",
        {"fichier": fichier(texte, encodage="cp1252")},
        format="multipart",
    )
    assert r.status_code == 200 and r.data["importes"] == 1, r.data
    assert Produit.objects.filter(nom="Café Touba").exists()


def test_import_colonnes_manquantes_et_droits(b4, client_de):  # noqa: F811
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import", {"fichier": fichier("nom;prix\nx;1\n")}, format="multipart"
    )
    assert r.status_code == 400 and r.data["code"] == "colonnes_manquantes"
    r = client_de(b4.caissier).post(
        "/api/v1/produits/import", {"fichier": fichier(CSV)}, format="multipart"
    )
    assert r.status_code == 403


def test_modele_csv(b4, client_de):  # noqa: F811
    r = client_de(b4.gerant).get("/api/v1/produits/import/modele.csv")
    assert r.status_code == 200
    texte = r.content.decode("utf-8-sig")
    assert texte.splitlines()[0].startswith("nom;categorie;unite;prix_vente")
    # Le modèle lui-même s'importe sans erreur (unités par défaut de la boutique).
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import?essai=1",
        {"fichier": SimpleUploadedFile("m.csv", r.content, content_type="text/csv")},
        format="multipart",
    )
    assert r.data["erreurs"] == [], r.data


def test_import_categorie_d_une_ligne_refusee_recreee_ensuite(b4, client_de):  # noqa: F811
    # Le code-barres trop long n'est refusé qu'après la création de la catégorie.
    texte = (
        "nom;categorie;unite;prix_vente;code_barres\n"
        f"Javel;Entretien;paquet;500;{'9' * 40}\n"
        "Savon;Entretien;paquet;300;\n"
    )
    r = client_de(b4.gerant).post(
        "/api/v1/produits/import", {"fichier": fichier(texte)}, format="multipart"
    )
    assert r.status_code == 200 and r.data["importes"] == 1, r.data
    assert [e["ligne"] for e in r.data["erreurs"]] == [2]
    assert r.data["categories_creees"] == ["Entretien"]
    savon = Produit.objects.get(boutique=b4.boutique, nom="Savon")
    assert Categorie.objects.filter(pk=savon.categorie_id, nom="Entretien").exists()
