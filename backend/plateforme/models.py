"""E9, E10 — Abonnements saisis à la main (SP-92) et événements d'usage anonymisés (SP-100)."""

from django.conf import settings
from django.db import models


class Abonnement(models.Model):
    class Statut(models.TextChoices):
        ESSAI = "essai", "Essai"
        PAYANT = "payant", "Payant"
        EXPIRE = "expire", "Expiré"

    boutique = models.OneToOneField(
        "boutiques.Boutique", on_delete=models.PROTECT, primary_key=True, related_name="abonnement"
    )
    statut = models.CharField(max_length=8, choices=Statut.choices, default=Statut.ESSAI)
    formule = models.CharField(max_length=40, blank=True)
    fin = models.DateField(null=True, blank=True, help_text="Échéance de l'abonnement payant.")
    note = models.CharField(max_length=255, blank=True)
    rappel_essai_pour = models.DateField(
        null=True, blank=True, help_text="Fin d'essai pour laquelle le rappel J-7 est parti."
    )
    modifie_par = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.PROTECT, null=True, blank=True, related_name="+"
    )
    modifie_le = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "abonnement"

    def __str__(self):
        return f"{self.boutique} — {self.get_statut_display()}"


class EvenementUsage(models.Model):
    """Compteur journalier par boutique. Aucun contenu de vente, aucun nom de client."""

    class Type(models.TextChoices):
        SYNCHRO = "synchro", "Envois de synchronisation"
        OPERATIONS = "operations", "Opérations appliquées"
        VENTES = "ventes", "Ventes enregistrées"
        REJETS = "rejets", "Opérations rejetées"

    boutique = models.ForeignKey("boutiques.Boutique", on_delete=models.PROTECT, related_name="+")
    jour = models.DateField()
    type = models.CharField(max_length=12, choices=Type.choices)
    valeur = models.PositiveIntegerField(default=0)

    class Meta:
        verbose_name = "événement d'usage"
        verbose_name_plural = "événements d'usage"
        constraints = [
            models.UniqueConstraint(fields=["boutique", "jour", "type"], name="usage_unique"),
        ]
        indexes = [models.Index(fields=["jour", "type"])]

    def __str__(self):
        return f"{self.jour} {self.type} = {self.valeur}"
