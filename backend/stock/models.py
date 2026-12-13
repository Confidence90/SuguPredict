"""Stock tenu en journal de mouvements (ADR-003). StockProduit n'est qu'un cache."""

import uuid

from django.core.exceptions import PermissionDenied
from django.db import models

from commun.models import ModeleBoutique


class MouvementStock(ModeleBoutique):
    class Type(models.TextChoices):
        VENTE = "vente", "Vente"
        ANNULATION_VENTE = "annulation_vente", "Annulation de vente"
        RECEPTION = "reception", "Réception"
        AJUSTEMENT = "ajustement", "Ajustement"
        INVENTAIRE = "inventaire", "Inventaire"
        STOCK_INITIAL = "stock_initial", "Stock initial"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    produit = models.ForeignKey(
        "catalogue.Produit", on_delete=models.PROTECT, related_name="mouvements"
    )
    type = models.CharField(max_length=20, choices=Type.choices)
    quantite = models.DecimalField(
        max_digits=12, decimal_places=3, help_text="Signée : négative pour une sortie."
    )
    motif = models.CharField(max_length=20, blank=True)
    note = models.CharField(max_length=255, blank=True)
    source_type = models.CharField(max_length=30, blank=True)
    source_id = models.UUIDField(null=True, blank=True)
    cree_par = models.ForeignKey(
        "boutiques.Membre", on_delete=models.PROTECT, null=True, related_name="+"
    )
    appareil_id = models.UUIDField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "mouvement de stock"
        verbose_name_plural = "mouvements de stock"
        indexes = [models.Index(fields=["produit", "-occurred_at"])]

    def __str__(self):
        return f"{self.get_type_display()} {self.quantite} × {self.produit_id}"

    def save(self, *args, **kwargs):
        if not self._state.adding:
            raise PermissionDenied("Un mouvement de stock ne se modifie pas.")
        super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        raise PermissionDenied("Un mouvement de stock ne se supprime pas.")


class StockProduit(ModeleBoutique):
    produit = models.OneToOneField(
        "catalogue.Produit", on_delete=models.PROTECT, primary_key=True, related_name="stock"
    )
    quantite = models.DecimalField(max_digits=12, decimal_places=3, default=0)
    version = models.PositiveIntegerField(default=1)
    maj_le = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "stock d'un produit"

    def __str__(self):
        return f"{self.produit_id} : {self.quantite}"


class Reception(ModeleBoutique):
    """SP-40 — Arrivée de marchandise d'un fournisseur ; jamais modifiée."""

    id = models.UUIDField(primary_key=True, help_text="Généré par le téléphone.")
    fournisseur = models.ForeignKey(
        "tiers.Fournisseur", on_delete=models.PROTECT, null=True, blank=True, related_name="+"
    )
    cree_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    appareil_id = models.UUIDField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)
    total = models.PositiveBigIntegerField(help_text="FCFA")

    class Meta:
        verbose_name = "réception"
        ordering = ["-occurred_at"]

    def __str__(self):
        return f"Réception {self.occurred_at:%d/%m/%Y} ({self.total} FCFA)"


class LigneReception(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    reception = models.ForeignKey(Reception, on_delete=models.PROTECT, related_name="lignes")
    produit = models.ForeignKey("catalogue.Produit", on_delete=models.PROTECT, related_name="+")
    quantite = models.DecimalField(max_digits=12, decimal_places=3)
    prix_achat_unitaire = models.PositiveBigIntegerField()
    prix_achat_moyen_apres = models.PositiveBigIntegerField(help_text="CUMP recalculé.")

    class Meta:
        verbose_name = "ligne de réception"

    def __str__(self):
        return f"{self.quantite} × {self.produit_id}"


class Inventaire(ModeleBoutique):
    """SP-42 — Comptage guidé par catégorie, repris autant de fois que nécessaire, puis validé
    par le gérant : les écarts deviennent des mouvements `inventaire`."""

    class Statut(models.TextChoices):
        EN_COURS = "en_cours", "En cours"
        VALIDE = "valide", "Validé"

    id = models.UUIDField(primary_key=True, help_text="Généré par le téléphone.")
    statut = models.CharField(max_length=10, choices=Statut.choices, default=Statut.EN_COURS)
    categories = models.ManyToManyField("catalogue.Categorie", blank=True, related_name="+")
    cree_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    valide_par = models.ForeignKey(
        "boutiques.Membre", on_delete=models.PROTECT, null=True, blank=True, related_name="+"
    )
    commence_le = models.DateTimeField()
    valide_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        verbose_name = "inventaire"
        ordering = ["-commence_le"]

    def __str__(self):
        return f"Inventaire du {self.commence_le:%d/%m/%Y} ({self.get_statut_display()})"


class LigneInventaire(models.Model):
    """Dernier comptage d'un produit ; l'écart est figé à la validation."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    inventaire = models.ForeignKey(Inventaire, on_delete=models.CASCADE, related_name="lignes")
    produit = models.ForeignKey("catalogue.Produit", on_delete=models.PROTECT, related_name="+")
    quantite_comptee = models.DecimalField(max_digits=12, decimal_places=3)
    compte_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    compte_le = models.DateTimeField()
    quantite_theorique = models.DecimalField(
        max_digits=12, decimal_places=3, null=True, blank=True, help_text="Figée à la validation."
    )
    prix_achat_moyen = models.PositiveBigIntegerField(null=True, blank=True)

    class Meta:
        verbose_name = "ligne d'inventaire"
        constraints = [
            models.UniqueConstraint(
                fields=["inventaire", "produit"], name="inventaire_produit_unique"
            )
        ]

    def __str__(self):
        return f"{self.produit_id} : {self.quantite_comptee}"
