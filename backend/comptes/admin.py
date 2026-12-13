from django import forms
from django.contrib import admin
from django.contrib.admin.forms import AdminAuthenticationForm

from . import mfa
from .models import Appareil, Utilisateur


class ConnexionAdminAvecCode(AdminAuthenticationForm):
    """SP-83 — L'administration Django exige aussi le code de double authentification."""

    code_mfa = forms.CharField(label="Code de double authentification", max_length=8)

    def confirm_login_allowed(self, user):
        super().confirm_login_allowed(user)
        if not user.mfa_secret:
            raise forms.ValidationError(
                "Configurez d'abord la double authentification (POST /api/v1/auth/mfa/"
                "configuration).",
                code="mfa_a_configurer",
            )
        if not mfa.verifier_code(user, self.cleaned_data.get("code_mfa", "")):
            raise forms.ValidationError(
                "Code de double authentification incorrect.", code="mfa_requis"
            )


admin.site.login_form = ConnexionAdminAvecCode


@admin.register(Utilisateur)
class UtilisateurAdmin(admin.ModelAdmin):
    list_display = ("telephone", "nom_complet", "est_verifie", "is_active", "cree_le")
    list_filter = ("est_verifie", "is_active", "est_admin_plateforme", "mfa_active")
    search_fields = ("telephone", "nom_complet")
    actions = ["activer"]
    exclude = ("password",)

    @admin.action(description="Activer les comptes sélectionnés (vérification manuelle)")
    def activer(self, request, queryset):
        queryset.update(est_verifie=True)


@admin.register(Appareil)
class AppareilAdmin(admin.ModelAdmin):
    list_display = ("id", "boutique", "membre", "modele", "derniere_synchro", "revoque")
    list_filter = ("revoque",)
