import secrets
import uuid

from django.conf import settings
from django.contrib.auth.base_user import AbstractBaseUser, BaseUserManager
from django.contrib.auth.hashers import check_password, make_password
from django.contrib.auth.models import PermissionsMixin
from django.db import models
from django.utils import timezone

from .telephone import normaliser_telephone


class GestionnaireUtilisateurs(BaseUserManager):
    use_in_migrations = True

    def create_user(self, telephone, mot_de_passe=None, **champs):
        telephone = normaliser_telephone(telephone)
        utilisateur = self.model(telephone=telephone, **champs)
        if mot_de_passe:
            utilisateur.set_password(mot_de_passe)
        else:
            utilisateur.set_unusable_password()
        utilisateur.save(using=self._db)
        return utilisateur

    def create_superuser(self, telephone, password=None, **champs):
        champs.update(is_staff=True, is_superuser=True, est_verifie=True, est_admin_plateforme=True)
        return self.create_user(telephone, password, **champs)


class Utilisateur(AbstractBaseUser, PermissionsMixin):
    """Personne physique. Peut travailler dans plusieurs boutiques (voir boutiques.Membre)."""

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    telephone = models.CharField("téléphone", max_length=16, unique=True)
    nom_complet = models.CharField(max_length=120)
    est_verifie = models.BooleanField(
        "vérifié",
        default=False,
        help_text="Numéro vérifié par SMS ou compte activé par l'admin plateforme (SP-10).",
    )
    doit_changer_mot_de_passe = models.BooleanField(
        default=False, help_text="Mot de passe provisoire donné par le gérant."
    )
    est_admin_plateforme = models.BooleanField(default=False)
    mfa_secret = models.CharField(
        "secret de double authentification", max_length=64, blank=True, editable=False
    )
    mfa_active = models.BooleanField("double authentification active", default=False)
    mfa_dernier_pas = models.BigIntegerField(default=0, editable=False)
    is_active = models.BooleanField("actif", default=True)
    is_staff = models.BooleanField(default=False)
    cree_le = models.DateTimeField(auto_now_add=True)

    objects = GestionnaireUtilisateurs()

    USERNAME_FIELD = "telephone"
    REQUIRED_FIELDS = ["nom_complet"]

    class Meta:
        verbose_name = "utilisateur"

    def __str__(self):
        return f"{self.nom_complet} ({self.telephone})"


class CodeVerification(models.Model):
    """Code à 6 chiffres envoyé par SMS ; stocké haché, valable 10 minutes, 5 essais."""

    utilisateur = models.ForeignKey(
        Utilisateur, on_delete=models.CASCADE, related_name="codes_verification"
    )
    code_hache = models.CharField(max_length=256)
    expire_le = models.DateTimeField()
    essais = models.PositiveSmallIntegerField(default=0)
    utilise = models.BooleanField(default=False)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "code de vérification"

    def __str__(self):
        return f"Code pour {self.utilisateur_id} (expire le {self.expire_le:%d/%m %H:%M})"

    @classmethod
    def emettre(cls, utilisateur) -> tuple["CodeVerification", str]:
        cls.objects.filter(utilisateur=utilisateur, utilise=False).update(utilise=True)
        code = f"{secrets.randbelow(1_000_000):06d}"
        objet = cls.objects.create(
            utilisateur=utilisateur,
            code_hache=make_password(code),
            expire_le=timezone.now() + settings.CODE_VERIFICATION_DUREE,
        )
        return objet, code

    def est_valide(self) -> bool:
        return (
            not self.utilise
            and self.expire_le > timezone.now()
            and self.essais < settings.CODE_VERIFICATION_ESSAIS_MAX
        )

    def verifier(self, code: str) -> bool:
        if not self.est_valide():
            return False
        self.essais += 1
        bon = check_password(code, self.code_hache)
        if bon:
            self.utilise = True
        self.save(update_fields=["essais", "utilise"])
        return bon


class Appareil(models.Model):
    """Téléphone enregistré : nécessaire à la synchronisation et à la révocation."""

    id = models.UUIDField(primary_key=True, help_text="Généré par l'application à l'installation.")
    boutique = models.ForeignKey(
        "boutiques.Boutique", on_delete=models.CASCADE, related_name="appareils"
    )
    membre = models.ForeignKey(
        "boutiques.Membre", on_delete=models.SET_NULL, null=True, related_name="appareils"
    )
    modele = models.CharField(max_length=120, blank=True)
    version_app = models.CharField(max_length=30, blank=True)
    derniere_synchro = models.DateTimeField(null=True, blank=True)
    revoque = models.BooleanField(default=False)
    cree_le = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name = "appareil"

    def __str__(self):
        return f"{self.modele or 'Appareil'} ({self.id})"
