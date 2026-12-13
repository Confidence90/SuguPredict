"""Dépenses (SP-50) et remboursements de dettes clients (SP-52)."""

import uuid

from django.db import models

from commun.models import ModeleBoutique


class Depense(ModeleBoutique):
    class Categorie(models.TextChoices):
        LOYER = "loyer", "Loyer"
        ELECTRICITE = "electricite", "Électricité, eau"
        TRANSPORT = "transport", "Transport"
        SALAIRES = "salaires", "Salaires"
        ACHATS_DIVERS = "achats_divers", "Petits achats"
        TAXES = "taxes", "Taxes, patente"
        TELEPHONE = "telephone", "Téléphone, internet"
        AUTRE = "autre", "Autre"

    id = models.UUIDField(primary_key=True, help_text="Généré par le téléphone.")
    categorie = models.CharField(max_length=20, choices=Categorie.choices)
    montant = models.PositiveBigIntegerField(help_text="FCFA")
    date = models.DateField()
    note = models.CharField(max_length=255, blank=True)
    archive = models.BooleanField(default=False, help_text="Dépense supprimée (trace conservée).")
    cree_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    occurred_at = models.DateTimeField()
    version = models.PositiveIntegerField(default=1)
    modifie_le = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "dépense"
        ordering = ["-date", "-occurred_at"]

    def __str__(self):
        return f"{self.get_categorie_display()} {self.montant} FCFA ({self.date:%d/%m/%Y})"


class Remboursement(ModeleBoutique):
    """Un client rembourse tout ou partie de sa dette ; jamais modifié."""

    class Mode(models.TextChoices):
        ESPECES = "especes", "Espèces"
        MOBILE_MONEY = "mobile_money_declare", "Mobile money (déclaré)"
        AUTRE = "autre", "Autre (déclaré)"

    id = models.UUIDField(primary_key=True, help_text="Généré par le téléphone.")
    client = models.ForeignKey(
        "tiers.Client", on_delete=models.PROTECT, related_name="remboursements"
    )
    montant = models.PositiveBigIntegerField(help_text="FCFA")
    mode = models.CharField(max_length=24, choices=Mode.choices, default=Mode.ESPECES)
    solde_apres = models.BigIntegerField(help_text="Dette du client après ce remboursement.")
    cree_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    appareil_id = models.UUIDField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "remboursement"
        ordering = ["-occurred_at", "-received_at"]

    def __str__(self):
        return f"{self.client} rembourse {self.montant} FCFA"


class ClotureCaisse(ModeleBoutique):
    """SP-53 — Clôture de caisse d'un jour. Une seule par jour : une nouvelle clôture du même jour
    remplace la précédente, dont l'état est gardé au journal d'audit."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    jour = models.DateField(help_text="Jour local de la boutique.")
    ventes_comptant = models.BigIntegerField(help_text="Ventes réglées en espèces.")
    remboursements_recus = models.BigIntegerField(help_text="Remboursements reçus en espèces.")
    depenses = models.BigIntegerField()
    solde_theorique = models.BigIntegerField()
    montant_compte = models.BigIntegerField()
    ecart = models.BigIntegerField(help_text="Montant compté − solde théorique.")
    note = models.CharField(max_length=255, blank=True)
    cloturee_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    appareil_id = models.UUIDField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    version = models.PositiveIntegerField(default=1)

    class Meta:
        verbose_name = "clôture de caisse"
        verbose_name_plural = "clôtures de caisse"
        ordering = ["-jour"]
        constraints = [
            models.UniqueConstraint(fields=["boutique", "jour"], name="cloture_jour_unique"),
        ]

    def __str__(self):
        return f"Clôture du {self.jour:%d/%m/%Y}"
