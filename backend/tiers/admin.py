from django.contrib import admin

from .models import Client, Fournisseur


@admin.register(Client)
class ClientAdmin(admin.ModelAdmin):
    list_display = ["nom", "boutique", "telephone", "solde_du", "archive"]
    search_fields = ["nom", "telephone"]


@admin.register(Fournisseur)
class FournisseurAdmin(admin.ModelAdmin):
    list_display = ["nom", "boutique", "telephone", "delai_livraison_jours", "archive"]
