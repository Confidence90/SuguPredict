"""Jours et périodes dans le fuseau de la boutique (Africa/Bamako par défaut)."""

from datetime import date, datetime, time, timedelta
from zoneinfo import ZoneInfo

from django.utils import timezone

from .erreurs import ErreurMetier

DUREE_MAX_JOURS = 366
AVERTISSEMENT = "Estimation de gestion, pas une comptabilité certifiée."


def fuseau(boutique) -> ZoneInfo:
    return ZoneInfo(boutique.fuseau)


def aujourd_hui(boutique) -> date:
    return timezone.now().astimezone(fuseau(boutique)).date()


def bornes(boutique, du: date, au: date) -> tuple[datetime, datetime]:
    """Début inclus de `du` et début exclu du lendemain de `au`, à l'heure de la boutique."""
    tz = fuseau(boutique)
    return datetime.combine(du, time.min, tz), datetime.combine(
        au + timedelta(days=1), time.min, tz
    )


def lire_jour(valeur, boutique, champ="jour") -> date:
    if not valeur:
        return aujourd_hui(boutique)
    if isinstance(valeur, date):
        return valeur
    try:
        return date.fromisoformat(str(valeur))
    except ValueError:
        raise ErreurMetier(
            f"Date invalide pour « {champ} » (AAAA-MM-JJ).", "date_invalide"
        ) from None


def lire_periode(params, boutique, defaut_jours=30) -> tuple[date, date]:
    """Lit `du` et `au` (inclus) ; par défaut, les `defaut_jours` derniers jours."""
    au = lire_jour(params.get("au"), boutique, "au")
    du = (
        lire_jour(params.get("du"), boutique, "du")
        if params.get("du")
        else au - timedelta(days=defaut_jours - 1)
    )
    if du > au:
        raise ErreurMetier("La date de début est après la date de fin.", "periode_invalide")
    if (au - du).days + 1 > DUREE_MAX_JOURS:
        raise ErreurMetier("La période ne peut pas dépasser un an.", "periode_trop_longue")
    return du, au
