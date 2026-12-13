"""SP-70 à SP-72 — Tableau de bord, ventes par période, produits les plus vendus, marges.

Tous les montants sont en FCFA entiers ; ce sont des estimations de gestion (SP-54).
"""

from datetime import timedelta
from decimal import Decimal

from django.db.models import Count, DecimalField, ExpressionWrapper, F, Sum
from django.db.models.functions import TruncDay, TruncMonth, TruncWeek

from commun.periodes import AVERTISSEMENT, bornes, fuseau
from finance.caisse import rapport_caisse
from finance.models import Depense
from stock.views import etat_stock
from tiers.models import Client
from ventes.models import LigneVente, Vente

PAS = {"jour": TruncDay, "semaine": TruncWeek, "mois": TruncMonth}
COUT_LIGNE = ExpressionWrapper(
    F("cout_unitaire") * F("quantite"), output_field=DecimalField(max_digits=24, decimal_places=3)
)


def _entier(valeur) -> int:
    return int(Decimal(valeur or 0).quantize(Decimal("1")))


def ventes_validees(boutique, du, au):
    debut, fin = bornes(boutique, du, au)
    return Vente.objects.filter(
        boutique=boutique,
        statut=Vente.Statut.VALIDEE,
        occurred_at__gte=debut,
        occurred_at__lt=fin,
    )


def lignes_validees(boutique, du, au):
    return LigneVente.objects.filter(vente__in=ventes_validees(boutique, du, au))


def resume(boutique, du, au) -> dict:
    """Chiffres d'une période : ventes, remises, marge brute, dépenses, bénéfice estimé."""
    ventes = ventes_validees(boutique, du, au).aggregate(
        nombre=Count("id"),
        brut=Sum("total_brut"),
        remises=Sum("remise"),
        net=Sum("total_net"),
        credit=Sum("montant_credit"),
    )
    lignes = lignes_validees(boutique, du, au).aggregate(
        ca=Sum("total_ligne"), cout=Sum(COUT_LIGNE)
    )
    depenses = (
        Depense.objects.filter(
            boutique=boutique, archive=False, date__gte=du, date__lte=au
        ).aggregate(t=Sum("montant"))["t"]
        or 0
    )
    marge_brute = (lignes["ca"] or 0) - _entier(lignes["cout"])
    remises = ventes["remises"] or 0
    nombre = ventes["nombre"]
    net = ventes["net"] or 0
    return {
        "ventes_nombre": nombre,
        "ventes_total": net,
        "remises": remises,
        "ventes_credit": ventes["credit"] or 0,
        "panier_moyen": round(net / nombre) if nombre else 0,
        "marge_brute": marge_brute,
        "depenses": depenses,
        "benefice_estime": marge_brute - remises - depenses,
    }


def ventes_par_periode(boutique, du, au, pas="jour") -> dict:
    tronquer = PAS[pas]
    tz = fuseau(boutique)
    groupes = (
        ventes_validees(boutique, du, au)
        .annotate(periode=tronquer("occurred_at", tzinfo=tz))
        .values("periode")
        .annotate(nombre=Count("id"), total=Sum("total_net"), remises=Sum("remise"))
        .order_by("periode")
    )
    trouves = {g["periode"].date(): g for g in groupes}
    series, curseur = [], du
    # Une ligne par période, même vide, pour que les graphiques gardent leur échelle de temps.
    vus = set()
    while curseur <= au:
        if pas == "jour":
            cle = curseur
        elif pas == "semaine":
            cle = curseur - timedelta(days=curseur.weekday())
        else:
            cle = curseur.replace(day=1)
        if cle not in vus:
            vus.add(cle)
            g = trouves.get(cle, {})
            series.append(
                {
                    "periode": cle.isoformat(),
                    "nombre": g.get("nombre", 0),
                    "total": g.get("total") or 0,
                    "remises": g.get("remises") or 0,
                }
            )
        curseur += timedelta(days=1)
    return {
        "du": du.isoformat(),
        "au": au.isoformat(),
        "pas": pas,
        "series": series,
        "totaux": resume(boutique, du, au),
        "avertissement": AVERTISSEMENT,
    }


def _par_produit(boutique, du, au):
    return (
        lignes_validees(boutique, du, au)
        .values("produit_id", "produit__nom", "produit__unite__code")
        .annotate(qte=Sum("quantite"), montant=Sum("total_ligne"), cout=Sum(COUT_LIGNE))
    )


def _ligne_produit(g) -> dict:
    return {
        "produit": str(g["produit_id"]),
        "nom": g["produit__nom"],
        "unite": g["produit__unite__code"],
        "quantite": f"{g['qte']:.3f}",
        "montant": g["montant"] or 0,
    }


def top_produits(boutique, du, au, limite=10) -> dict:
    groupes = list(_par_produit(boutique, du, au))
    par_quantite = sorted(groupes, key=lambda g: (-g["qte"], g["produit__nom"]))[:limite]
    par_montant = sorted(groupes, key=lambda g: (-(g["montant"] or 0), g["produit__nom"]))[:limite]
    return {
        "du": du.isoformat(),
        "au": au.isoformat(),
        "par_quantite": [_ligne_produit(g) for g in par_quantite],
        "par_montant": [_ligne_produit(g) for g in par_montant],
        "avertissement": AVERTISSEMENT,
    }


def marges(boutique, du, au) -> dict:
    """SP-72 — Marge par produit au prix d'achat moyen enregistré au moment de chaque vente."""
    produits = []
    for g in _par_produit(boutique, du, au):
        montant = g["montant"] or 0
        marge = montant - _entier(g["cout"])
        produits.append(
            {
                **_ligne_produit(g),
                "cout": _entier(g["cout"]),
                "marge": marge,
                "taux": round(marge * 100 / montant, 1) if montant else None,
            }
        )
    produits.sort(key=lambda p: (-p["marge"], p["nom"]))
    return {
        "du": du.isoformat(),
        "au": au.isoformat(),
        "produits": produits,
        "totaux": resume(boutique, du, au),
        "avertissement": AVERTISSEMENT
        + " Les remises et les dépenses ne sont pas réparties par produit.",
    }


def tableau_de_bord(boutique, jour) -> dict:
    """SP-70 — Vue du jour du gérant, comparée à la veille, avec les 7 derniers jours."""
    stock = etat_stock(boutique)
    alertes = [p for p in stock["produits"] if p["sous_seuil"]]
    dettes = Client.objects.filter(boutique=boutique, archive=False, solde_du__gt=0).aggregate(
        total=Sum("solde_du"), nombre=Count("id")
    )
    caisse = rapport_caisse(boutique, jour)
    return {
        "jour": jour.isoformat(),
        "aujourd_hui": resume(boutique, jour, jour),
        "hier": resume(boutique, jour - timedelta(days=1), jour - timedelta(days=1)),
        "sept_jours": ventes_par_periode(boutique, jour - timedelta(days=6), jour)["series"],
        "top_produits": top_produits(boutique, jour, jour, limite=5)["par_montant"],
        "stock": {
            "sous_seuil": len(alertes),
            "alertes": [
                {k: p[k] for k in ("produit", "nom", "unite", "quantite", "seuil_minimum")}
                for p in alertes[:10]
            ],
            "valeur_totale": stock["valeur_totale"],
        },
        "dettes": {"total": dettes["total"] or 0, "debiteurs": dettes["nombre"]},
        "caisse": {
            "solde_theorique": caisse["solde_theorique"],
            "cloturee": caisse["cloture"] is not None,
            "ecart": caisse["cloture"]["ecart"] if caisse["cloture"] else None,
        },
        "avertissement": AVERTISSEMENT,
    }
