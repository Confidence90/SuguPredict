"""Catalogue (E2) : catégories, unités, produits. Référentiels versionnés, jamais supprimés."""

import uuid

from django.db import models
from django.db.models.functions import Lower

from commun.models import ModeleBoutique

from .texte import normaliser_recherche


class Categorie(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    nom = models.CharField(max_length=60)
    ordre = models.PositiveIntegerField(default=0)
    archive = models.BooleanField(default=False)
    version = models.PositiveIntegerField(default=1)

    class Meta:
        verbose_name = "catégorie"
        ordering = ["ordre", "nom"]
        constraints = [
            models.UniqueConstraint("boutique", Lower("nom"), name="categorie_nom_unique"),
        ]

    def __str__(self):
        return self.nom


UNITES_PAR_DEFAUT = [
    ("piece", "Pièce", False),
    ("paquet", "Paquet", False),
    ("carton", "Carton", False),
    ("sac", "Sac", False),
    ("kg", "Kilogramme", True),
    ("litre", "Litre", True),
]


class Unite(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    code = models.SlugField(max_length=20)
    libelle = models.CharField(max_length=40)
    decimale = models.BooleanField(default=False, help_text="Autorise 0,5 kg ou 1,5 litre.")
    archive = models.BooleanField(default=False)
    version = models.PositiveIntegerField(default=1)

    class Meta:
        verbose_name = "unité"
        ordering = ["libelle"]
        constraints = [
            models.UniqueConstraint(fields=["boutique", "code"], name="unite_code_unique"),
        ]

    def __str__(self):
        return self.libelle


class Produit(ModeleBoutique):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, help_text="Peut venir du client.")
    categorie = models.ForeignKey(
        Categorie, on_delete=models.PROTECT, null=True, blank=True, related_name="produits"
    )
    unite = models.ForeignKey(Unite, on_delete=models.PROTECT, related_name="produits")
    nom = models.CharField(max_length=120)
    nom_recherche = models.CharField(max_length=120, db_index=True, editable=False)
    code_barres = models.CharField(max_length=32, blank=True)
    prix_vente = models.PositiveBigIntegerField(help_text="FCFA")
    prix_achat_moyen = models.PositiveBigIntegerField(default=0, help_text="FCFA, CUMP")
    seuil_minimum = models.DecimalField(max_digits=12, decimal_places=3, default=0)
    archive = models.BooleanField(default=False)
    version = models.PositiveIntegerField(default=1)
    cree_le = models.DateTimeField(auto_now_add=True)
    modifie_le = models.DateTimeField(auto_now=True)

    class Meta:
        verbose_name = "produit"
        ordering = ["nom_recherche"]
        constraints = [
            models.UniqueConstraint(
                fields=["boutique", "code_barres"],
                condition=~models.Q(code_barres=""),
                name="produit_code_barres_unique",
            ),
        ]

    def __str__(self):
        return self.nom

    def save(self, *args, **kwargs):
        self.nom_recherche = normaliser_recherche(self.nom)
        super().save(*args, **kwargs)
