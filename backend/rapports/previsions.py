"""Prévision de réapprovisionnement, première version (avant la prévision « IA » post-pilote).

Méthode volontairement simple et explicable au commerçant :

- demande journalière = 0,6 × moyenne des 7 derniers jours + 0,4 × moyenne des 28 derniers
  jours (ventes validées ; un produit plus jeune que 28 jours est divisé par son âge, 7 jours
  au moins) ;
- délai = délai de livraison du dernier fournisseur du produit, 3 jours sinon ;
- quantité à commander = demande × (délai + couverture voulue) − stock, arrondie à l'unité
  supérieure pour les unités qui ne se fractionnent pas ;
- confiance faible tant que le produit a moins de 7 jours de ventes sur 28.

Ce sont des estimations de gestion : le commerçant garde la main sur la commande.
"""

import math
from collections import defaultdict
from datetime import timedelta
from decimal import Decimal

from django.db.models import Sum
from django.db.models.functions import TruncDay

from catalogue.models import Produit
from commun.periodes import AVERTISSEMENT, aujourd_hui, fuseau
from stock.models import LigneReception

from .calculs import lignes_validees

FENETRE = 28
RECENT = 7
POIDS_RECENT = Decimal("0.6")
DELAI_PAR_DEFAUT = 3
COUVERTURE_PAR_DEFAUT = 7


def _delais_fournisseurs(boutique):
    """Produit → (nom du fournisseur, délai) de sa dernière réception avec fournisseur."""
    resultat = {}
    lignes = (
        LigneReception.objects.filter(
            reception__boutique=boutique, reception__fournisseur__isnull=False
        )
        .select_related("reception__fournisseur")
        .order_by("produit_id", "-reception__occurred_at")
    )
    for ligne in lignes:
        if ligne.produit_id in resultat:
            continue
        f = ligne.reception.fournisseur
        resultat[ligne.produit_id] = (f.nom, f.delai_livraison_jours)
    return resultat


def _ventes_par_jour(boutique, du, au):
    """Produit → {jour: quantité vendue}."""
    par_produit = defaultdict(dict)
    lignes = (
        lignes_validees(boutique, du, au)
        .annotate(jour=TruncDay("vente__occurred_at", tzinfo=fuseau(boutique)))
        .values("produit_id", "jour")
        .annotate(qte=Sum("quantite"))
    )
    for ligne in lignes:
        par_produit[ligne["produit_id"]][ligne["jour"].date()] = ligne["qte"]
    return par_produit


def reapprovisionnement(boutique, couverture=COUVERTURE_PAR_DEFAUT, jour=None):
    jour = jour or aujourd_hui(boutique)
    debut = jour - timedelta(days=FENETRE - 1)
    debut_recent = jour - timedelta(days=RECENT - 1)
    ventes = _ventes_par_jour(boutique, debut, jour)
    fournisseurs = _delais_fournisseurs(boutique)
    catalogue = (
        Produit.objects.filter(boutique=boutique, archive=False)
        .select_related("unite", "stock")
        .order_by("nom")
    )
    tz = fuseau(boutique)

    produits = []
    for p in catalogue:
        pid = p.pk
        jours_ventes = ventes.get(pid, {})
        age = max(RECENT, min(FENETRE, (jour - p.cree_le.astimezone(tz).date()).days + 1))
        total = sum(jours_ventes.values(), Decimal(0))
        recent = sum((q for j, q in jours_ventes.items() if j >= debut_recent), Decimal(0))
        moyenne = total / age
        moyenne_recente = recent / min(RECENT, age)
        demande = POIDS_RECENT * moyenne_recente + (1 - POIDS_RECENT) * moyenne

        nom_fournisseur, delai = fournisseurs.get(pid, (None, None))
        delai = delai or DELAI_PAR_DEFAUT
        stock = getattr(p, "stock", None)
        quantite = stock.quantite if stock is not None else Decimal(0)
        besoin = demande * (delai + couverture) - quantite
        a_commander = max(Decimal(0), besoin)
        if not p.unite.decimale:
            a_commander = Decimal(math.ceil(a_commander))
        else:
            a_commander = a_commander.quantize(Decimal("0.001"))
        jours_restants = None if demande == 0 else float(round(max(quantite, 0) / demande, 1))

        if quantite <= 0 and demande > 0:
            statut = "rupture"
        elif jours_restants is not None and jours_restants <= delai:
            statut = "urgent"
        elif a_commander > 0:
            statut = "a_prevoir"
        else:
            statut = "suffisant"

        produits.append(
            {
                "produit": str(pid),
                "nom": p.nom,
                "unite": p.unite.code,
                "quantite": f"{quantite:.3f}",
                "demande_jour": str(demande.quantize(Decimal("0.001"))),
                "jours_restants": jours_restants,
                "fournisseur": nom_fournisseur,
                "delai_jours": delai,
                "a_commander": f"{a_commander:.3f}",
                "cout_estime": int((a_commander * p.prix_achat_moyen).quantize(Decimal("1"))),
                "statut": statut,
                "confiance": "normale" if len(jours_ventes) >= RECENT else "faible",
            }
        )

    ordre = {"rupture": 0, "urgent": 1, "a_prevoir": 2, "suffisant": 3}
    produits.sort(key=lambda x: (ordre[x["statut"]], x["jours_restants"] or 1e9, x["nom"]))
    a_commander = [x for x in produits if x["statut"] != "suffisant"]
    return {
        "jour": jour.isoformat(),
        "couverture_jours": couverture,
        "methode": (
            f"Demande : moyenne des ventes, plus de poids aux {RECENT} derniers jours "
            f"(sur {FENETRE} jours). Commande : demande × (délai du fournisseur + "
            f"{couverture} jours) − stock."
        ),
        "produits": produits,
        "resume": {
            "a_commander": len(a_commander),
            "ruptures": sum(1 for x in produits if x["statut"] == "rupture"),
            "cout_estime": sum(x["cout_estime"] for x in a_commander),
        },
        "avertissement": AVERTISSEMENT,
    }
