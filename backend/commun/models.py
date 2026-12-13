"""Base des modèles métier cloisonnés par boutique (ADR-005)."""

from django.db import models


class RequeteBoutique(models.QuerySet):
    def de_la_boutique(self, boutique):
        if boutique is None:
            raise ValueError("Une boutique est obligatoire pour lire des données métier.")
        return self.filter(boutique=boutique)


class ModeleBoutique(models.Model):
    """Toute table métier hérite de ce modèle : elle porte `boutique` et se lit par boutique."""

    boutique = models.ForeignKey("boutiques.Boutique", on_delete=models.PROTECT, db_index=True)

    objects = RequeteBoutique.as_manager()

    class Meta:
        abstract = True
