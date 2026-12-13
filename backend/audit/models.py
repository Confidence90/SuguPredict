"""SP-80 — Journal d'audit : écrit dans la même transaction que l'opération, jamais modifié."""

import uuid

from django.core.exceptions import PermissionDenied
from django.db import models

from commun.models import ModeleBoutique


class JournalAudit(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    membre = models.ForeignKey(
        "boutiques.Membre", on_delete=models.PROTECT, null=True, blank=True, related_name="+"
    )
    appareil_id = models.UUIDField(null=True, blank=True)
    action = models.CharField(max_length=60, db_index=True)
    objet_type = models.CharField(max_length=40)
    objet_id = models.CharField(max_length=64)
    avant = models.JSONField(null=True, blank=True)
    apres = models.JSONField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "entrée du journal d'audit"
        verbose_name_plural = "journal d'audit"
        ordering = ["-occurred_at"]
        indexes = [models.Index(fields=["boutique", "-occurred_at"])]

    def __str__(self):
        return f"{self.action} {self.objet_type}:{self.objet_id}"

    def save(self, *args, **kwargs):
        if not self._state.adding:
            raise PermissionDenied("Le journal d'audit ne se modifie pas.")
        super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise PermissionDenied("Le journal d'audit ne se supprime pas.")
