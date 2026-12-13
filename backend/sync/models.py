"""Synchronisation (docs/conception/04-synchronisation.md)."""

from django.db import models

from commun.models import ModeleBoutique


class OperationRecue(ModeleBoutique):
    """Une opération poussée par un téléphone. `op_id` en clé primaire : idempotence (SP-62)."""

    class Statut(models.TextChoices):
        APPLIQUEE = "appliquee", "Appliquée"
        REJETEE = "rejetee", "Rejetée"

    op_id = models.UUIDField(primary_key=True)
    appareil = models.ForeignKey("comptes.Appareil", on_delete=models.PROTECT, related_name="+")
    membre = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    type = models.CharField(max_length=40)
    statut = models.CharField(max_length=10, choices=Statut.choices)
    motif = models.CharField(max_length=40, blank=True)
    detail = models.JSONField(null=True, blank=True)
    resultat = models.JSONField(null=True, blank=True)
    payload = models.JSONField()
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "opération reçue"
        verbose_name_plural = "opérations reçues"
        indexes = [models.Index(fields=["boutique", "statut", "-received_at"])]

    def __str__(self):
        return f"{self.type} {self.op_id} ({self.statut})"


class Changement(ModeleBoutique):
    """Journal servant au pull : une ligne par entité modifiée ; `seq` sert de curseur."""

    class Operation(models.TextChoices):
        UPSERT = "upsert", "Création ou modification"
        ARCHIVE = "archive", "Archivage"

    seq = models.BigAutoField(primary_key=True)
    entite = models.CharField(max_length=30)
    entite_id = models.UUIDField()
    operation = models.CharField(max_length=10, choices=Operation.choices, default="upsert")
    version = models.PositiveIntegerField(default=1)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "changement"
        indexes = [models.Index(fields=["boutique", "seq"])]

    def __str__(self):
        return f"#{self.seq} {self.entite}:{self.entite_id}"


def noter_changement(boutique, entite, entite_id, *, version=1, archive=False):
    return Changement.objects.create(
        boutique=boutique,
        entite=entite,
        entite_id=entite_id,
        version=version,
        operation=Changement.Operation.ARCHIVE if archive else Changement.Operation.UPSERT,
    )
