from django.contrib import admin

from .models import Appareil, Utilisateur


@admin.register(Utilisateur)
class UtilisateurAdmin(admin.ModelAdmin):
    list_display = ("telephone", "nom_complet", "est_verifie", "is_active", "cree_le")
    list_filter = ("est_verifie", "is_active", "est_admin_plateforme")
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
