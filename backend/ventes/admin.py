from django.contrib import admin

from .models import LigneVente, Reglement, Vente


class LigneVenteEnLigne(admin.TabularInline):
    model = LigneVente
    extra = 0
    can_delete = False


class ReglementEnLigne(admin.TabularInline):
    model = Reglement
    extra = 0
    can_delete = False


@admin.register(Vente)
class VenteAdmin(admin.ModelAdmin):
    list_display = ["numero", "boutique", "occurred_at", "total_net", "statut"]
    list_filter = ["statut"]
    search_fields = ["numero"]
    inlines = [LigneVenteEnLigne, ReglementEnLigne]
