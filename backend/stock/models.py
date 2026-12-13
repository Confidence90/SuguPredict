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
