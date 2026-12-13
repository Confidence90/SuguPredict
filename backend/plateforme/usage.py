"""SP-100 — Mesure de l'usage : compteurs journaliers anonymes, et indicateurs du pilote."""

import hashlib
import hmac
from datetime import timedelta

from django.conf import settings
from django.db.models import Count, F, Sum
from django.utils import timezone

from boutiques.models import Boutique

from .models import EvenementUsage


def noter(boutique, **compteurs):
    """Ajoute des valeurs aux compteurs du jour (jour UTC du serveur). Ignore les zéros."""
    jour = timezone.now().date()
    for type_, valeur in compteurs.items():
        if not valeur:
            continue
        ligne, cree = EvenementUsage.objects.get_or_create(
            boutique=boutique, jour=jour, type=type_, defaults={"valeur": valeur}
        )
        if not cree:
            EvenementUsage.objects.filter(pk=ligne.pk).update(valeur=F("valeur") + valeur)


def pseudonyme(boutique_id) -> str:
    """Identifiant stable mais non réversible, pour les exports d'usage."""
    cle = settings.SECRET_KEY.encode()
    return "B-" + hmac.new(cle, str(boutique_id).encode(), hashlib.sha256).hexdigest()[:10]


def indicateurs(aujourd_hui=None) -> dict:
    """Activation, jours actifs et rétention à 30 jours, calculés sur les compteurs d'usage.

    - active : au moins une opération appliquée ce jour-là ;
    - activée : au moins une vente depuis sa création ;
    - retenue à 30 j : créée il y a 30 jours ou plus, et active dans les 7 derniers jours.
    """
    aujourd_hui = aujourd_hui or timezone.now().date()
    debut_30 = aujourd_hui - timedelta(days=29)
    debut_7 = aujourd_hui - timedelta(days=6)
    boutiques = Boutique.objects.all()
    total = boutiques.count()
    actifs = EvenementUsage.objects.filter(type=EvenementUsage.Type.OPERATIONS, valeur__gt=0)
    activees = set(
        EvenementUsage.objects.filter(type=EvenementUsage.Type.VENTES, valeur__gt=0)
        .values_list("boutique_id", flat=True)
        .distinct()
    )
    jours_actifs = dict(
        actifs.filter(jour__gte=debut_30)
        .values("boutique_id")
        .annotate(n=Count("jour", distinct=True))
        .values_list("boutique_id", "n")
    )
    actives_7j = set(
        actifs.filter(jour__gte=debut_7).values_list("boutique_id", flat=True).distinct()
    )
    anciennes = set(
        boutiques.filter(cree_le__date__lte=aujourd_hui - timedelta(days=30)).values_list(
            "id", flat=True
        )
    )
    par_jour = {
        (e["jour"], e["type"]): e["v"]
        for e in EvenementUsage.objects.filter(jour__gte=debut_30)
        .values("jour", "type")
        .annotate(v=Sum("valeur"))
    }
    actives_par_jour = dict(
        actifs.filter(jour__gte=debut_30)
        .values("jour")
        .annotate(n=Count("boutique", distinct=True))
        .values_list("jour", "n")
    )
    serie = []
    for i in range(30):
        jour = debut_30 + timedelta(days=i)
        serie.append(
            {
                "jour": jour.isoformat(),
                "ventes": par_jour.get((jour, "ventes"), 0),
                "rejets": par_jour.get((jour, "rejets"), 0),
                "boutiques_actives": actives_par_jour.get(jour, 0),
            }
        )
    return {
        "jour": aujourd_hui.isoformat(),
        "boutiques": {
            "total": total,
            **{s: n for s, n in boutiques.values_list("statut").annotate(n=Count("id")).order_by()},
        },
        "activation": {
            "activees": len(activees),
            "taux": round(len(activees) * 100 / total, 1) if total else None,
        },
        "jours_actifs_30j": {
            "moyenne": round(sum(jours_actifs.values()) / total, 1) if total else None,
            "par_boutique": sorted(
                ({"boutique": pseudonyme(b), "jours": n} for b, n in jours_actifs.items()),
                key=lambda x: -x["jours"],
            ),
        },
        "retention_30j": {
            "eligibles": len(anciennes),
            "retenues": len(anciennes & actives_7j),
            "taux": round(len(anciennes & actives_7j) * 100 / len(anciennes), 1)
            if anciennes
            else None,
        },
        "actives_7j": len(actives_7j),
        "par_jour": serie,
        "erreurs_synchro_30j": sum(s["rejets"] for s in serie),
    }


def evenements_anonymises(du, au):
    """Lignes (pseudonyme, jour, type, valeur) pour l'export CSV."""
    return [
        (pseudonyme(e.boutique_id), e.jour.isoformat(), e.type, e.valeur)
        for e in EvenementUsage.objects.filter(jour__gte=du, jour__lte=au).order_by(
            "jour", "boutique_id", "type"
        )
    ]
