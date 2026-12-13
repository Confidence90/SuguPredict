import uuid

from django.conf import settings
from django.db import models, transaction


class Boutique(models.Model):
    class Statut(models.TextChoices):
        ESSAI = "essai", "Essai"
        ACTIVE = "active", "Active"
        SUSPENDUE = "suspendue", "Suspendue"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    nom = models.CharField(max_length=120)
    adresse = models.CharField(max_length=255, blank=True)
    telephone = models.CharField(max_length=16, blank=True)
    devise = models.CharField(max_length=3, default="XOF", editable=False)
    fuseau = models.CharField(max_length=40, default="Africa/Bamako", editable=False)
    logo = models.ImageField(upload_to="logos/", blank=True, null=True)
    plafond_remise_pct = models.PositiveSmallIntegerField(
        default=0, help_text="Remise maximale sans PIN du gérant, en % (SP-31)."
    )
    statut = models.CharField(max_length=10, choices=Statut.choices, default=Statut.ESSAI)
    fin_essai = models.DateField(null=True, blank=True)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "boutique"

    def __str__(self):
        return self.nom


class Role(models.TextChoices):
    GERANT = "gerant", "Gérant"
    CAISSIER = "caissier", "Caissier"
    MAGASINIER = "magasinier", "Magasinier"
    COMPTABLE = "comptable", "Comptable"


LETTRE_PREFIXE = {
    Role.GERANT: "G",
    Role.CAISSIER: "C",
    Role.MAGASINIER: "M",
    Role.COMPTABLE: "K",
}


class Membre(models.Model):
    """Lien entre une personne et une boutique, avec un rôle. Un compte par personne (SP-12)."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    boutique = models.ForeignKey(Boutique, on_delete=models.PROTECT, related_name="membres")
    utilisateur = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name="adhesions"
    )
    role = models.CharField(max_length=12, choices=Role.choices)
    actif = models.BooleanField(default=True)
    pin_hache = models.CharField(max_length=256, blank=True)
    prefixe_recu = models.CharField(
        max_length=6, help_text="Préfixe des numéros de reçu de ce membre, ex. C2 (voir doc 04)."
    )
    cree_le = models.DateTimeField(auto_now_add=True)
    desactive_le = models.DateTimeField(null=True, blank=True)

    class Meta:
        verbose_name = "membre"
        constraints = [
            models.UniqueConstraint(fields=["boutique", "utilisateur"], name="membre_unique"),
            models.UniqueConstraint(fields=["boutique", "prefixe_recu"], name="prefixe_unique"),
        ]

    def __str__(self):
        return f"{self.utilisateur} — {self.get_role_display()} @ {self.boutique}"

    @classmethod
    @transaction.atomic
    def creer(cls, boutique, utilisateur, role):
        """Crée un membre avec le premier préfixe de reçu libre pour son rôle (C1, C2…)."""
        Boutique.objects.select_for_update().filter(pk=boutique.pk).first()
        lettre = LETTRE_PREFIXE[Role(role)]
        pris = set(
            cls.objects.filter(boutique=boutique, prefixe_recu__startswith=lettre).values_list(
                "prefixe_recu", flat=True
            )
        )
        n = 1
        while f"{lettre}{n}" in pris:
            n += 1
        from sync.models import noter_changement

        membre = cls.objects.create(
            boutique=boutique, utilisateur=utilisateur, role=role, prefixe_recu=f"{lettre}{n}"
        )
        noter_changement(boutique, "membre", membre.pk)
        return membre
