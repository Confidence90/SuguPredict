from django.db import transaction
from django.utils import timezone

from .models import JournalAudit


def journaliser(
    membre,
    action,
    objet,
    avant=None,
    apres=None,
    *,
    boutique=None,
    appareil_id=None,
    occurred_at=None,
):
    """Ajoute une entrée d'audit. Doit être appelé dans la transaction de l'opération."""
    if not transaction.get_connection().in_atomic_block:
        raise RuntimeError("journaliser() doit être appelé dans une transaction.")
    return JournalAudit.objects.create(
        boutique=boutique or membre.boutique,
        membre=membre,
        appareil_id=appareil_id,
        action=action,
        objet_type=objet._meta.model_name,
        objet_id=str(objet.pk),
        avant=avant,
        apres=apres,
        occurred_at=occurred_at or timezone.now(),
    )
