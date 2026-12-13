from django.db.models.signals import post_save
from django.dispatch import receiver

from boutiques.models import Boutique
from sync.models import noter_changement

from .models import UNITES_PAR_DEFAUT, Unite


@receiver(post_save, sender=Boutique, dispatch_uid="unites_par_defaut")
def creer_unites_par_defaut(sender, instance, created, raw=False, **kwargs):
    """Chaque nouvelle boutique reçoit les unités courantes (pièce, paquet, kg…)."""
    if not created or raw:
        return
    for code, libelle, decimale in UNITES_PAR_DEFAUT:
        unite = Unite.objects.create(
            boutique=instance, code=code, libelle=libelle, decimale=decimale
        )
        noter_changement(instance, "unite", unite.id)
