"""Ventes (E3). Une vente n'est jamais modifiée ni supprimée : seulement annulée (SP-35)."""

import uuid

from django.db import models

from commun.models import ModeleBoutique


class Vente(ModeleBoutique):
    class Statut(models.TextChoices):
        VALIDEE = "validee", "Validée"
        ANNULEE = "annulee", "Annulée"

    id = models.UUIDField(primary_key=True, help_text="Généré par le téléphone.")
    numero = models.CharField(max_length=20, help_text="Préfixe + compteur : C2-000153")
    cree_par = models.ForeignKey("boutiques.Membre", on_delete=models.PROTECT, related_name="+")
    appareil_id = models.UUIDField(null=True, blank=True)
    occurred_at = models.DateTimeField()
    received_at = models.DateTimeField(auto_now_add=True)
    total_brut = models.PositiveBigIntegerField()
    remise = models.PositiveBigIntegerField(default=0)
    total_net = models.PositiveBigIntegerField()
    montant_credit = models.PositiveBigIntegerField(default=0)
    client = models.ForeignKey(
        "tiers.Client", on_delete=models.PROTECT, null=True, blank=True, related_name="ventes"
    )
    remise_autorisee_par = models.ForeignKey(
        "boutiques.Membre",
        on_delete=models.PROTECT,
        null=True,
        blank=True,
        related_name="+",
        help_text="Gérant dont le PIN a autorisé une remise au-delà du plafond (SP-31).",
    )
    statut = models.CharField(max_length=10, choices=Statut.choices, default=Statut.VALIDEE)
    annulee_par = models.ForeignKey(
        "boutiques.Membre", on_delete=models.PROTECT, null=True, blank=True, related_name="+"
    )
    motif_annulation = models.CharField(max_length=255, blank=True)
    annulee_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        verbose_name = "vente"
        ordering = ["-occurred_at"]
        constraints = [
            models.UniqueConstraint(fields=["boutique", "numero"], name="vente_numero_unique"),
        ]
        indexes = [models.Index(fields=["boutique", "-occurred_at"])]

    def __str__(self):
        return self.numero


class LigneVente(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    vente = models.ForeignKey(Vente, on_delete=models.PROTECT, related_name="lignes")
    produit = models.ForeignKey("catalogue.Produit", on_delete=models.PROTECT, related_name="+")
    libelle = models.CharField(max_length=120, help_text="Nom du produit au moment de la vente.")
    quantite = models.DecimalField(max_digits=12, decimal_places=3)
    prix_unitaire = models.PositiveBigIntegerField(help_text="Prix appliqué au comptoir.")
    prix_catalogue = models.PositiveBigIntegerField(help_text="Prix du catalogue à la réception.")
    cout_unitaire = models.PositiveBigIntegerField(help_text="Prix d'achat moyen, pour la marge.")
    total_ligne = models.PositiveBigIntegerField()

    class Meta:
        verbose_name = "ligne de vente"

    def __str__(self):
        return f"{self.quantite} × {self.libelle}"

    @property
    def prix_different(self):
        return self.prix_unitaire != self.prix_catalogue


class Reglement(models.Model):
    class Mode(models.TextChoices):
        ESPECES = "especes", "Espèces"
        MOBILE_MONEY_DECLARE = "mobile_money_declare", "Mobile money (déclaré)"
        AUTRE = "autre", "Autre (déclaré)"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    vente = models.ForeignKey(Vente, on_delete=models.PROTECT, related_name="reglements")
    mode = models.CharField(max_length=24, choices=Mode.choices)
    montant = models.PositiveBigIntegerField()
    reference = models.CharField(max_length=60, blank=True, help_text="Texte libre, non vérifié.")

    class Meta:
        verbose_name = "règlement"

    def __str__(self):
        return f"{self.get_mode_display()} {self.montant}"
