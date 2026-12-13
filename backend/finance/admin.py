from django.contrib import admin

from .models import ClotureCaisse, Depense, Remboursement


@admin.register(Depense)
class DepenseAdmin(admin.ModelAdmin):
    list_display = ["date", "categorie", "montant", "boutique", "archive"]
    list_filter = ["categorie", "archive"]


@admin.register(Remboursement)
class RemboursementAdmin(admin.ModelAdmin):
    list_display = ["occurred_at", "client", "montant", "mode", "boutique"]


@admin.register(ClotureCaisse)
class ClotureCaisseAdmin(admin.ModelAdmin):
    list_display = ["jour", "boutique", "solde_theorique", "montant_compte", "ecart"]
    readonly_fields = [f.name for f in ClotureCaisse._meta.fields]
