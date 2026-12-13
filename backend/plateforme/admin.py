from django.contrib import admin

from .models import Abonnement, EvenementUsage


@admin.register(Abonnement)
class AbonnementAdmin(admin.ModelAdmin):
    list_display = ["boutique", "statut", "formule", "fin", "modifie_le"]
    list_filter = ["statut"]


@admin.register(EvenementUsage)
class EvenementUsageAdmin(admin.ModelAdmin):
    list_display = ["jour", "boutique", "type", "valeur"]
    list_filter = ["type"]
