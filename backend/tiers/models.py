"""Clients (vente à crédit, SP-33) et fournisseurs (SP-46). Référentiels versionnés."""

import uuid

from django.db import models

from commun.models import ModeleBoutique


class Client(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, help_text="Peut venir du client.")
    nom = models.CharField(max_length=120)
    telephone = models.CharField(max_length=16, blank=True)
    plafond_credit = models.PositiveBigIntegerField(
        null=True, blank=True, help_text="FCFA ; vide = pas de plafond."
    )
    solde_du = models.BigIntegerField(
        default=0, help_text="Cache : ventes à crédit validées − remboursements."
    )
    dette_depuis = models.DateTimeField(
        null=True,
        blank=True,
        help_text="Début de la dette en cours (première vente à crédit après un solde nul).",
    )
    archive = models.BooleanField(default=False)
    version = models.PositiveIntegerField(default=1)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "client"
        ordering = ["nom"]

    def __str__(self):
        return self.nom


class Fournisseur(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, help_text="Peut venir du client.")
    nom = models.CharField(max_length=120)
    telephone = models.CharField(max_length=16, blank=True)
    delai_livraison_jours = models.PositiveSmallIntegerField(
        null=True, blank=True, help_text="Délai habituel, utile à la future prévision."
    )
    archive = models.BooleanField(default=False)
    version = models.PositiveIntegerField(default=1)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "fournisseur"
        ordering = ["nom"]

    def __str__(self):
        return self.nom
