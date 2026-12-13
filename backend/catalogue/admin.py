from django.contrib import admin

from .models import Categorie, Produit, Unite


@admin.register(Produit)
class ProduitAdmin(admin.ModelAdmin):
    list_display = ["nom", "boutique", "prix_vente", "archive"]
    search_fields = ["nom_recherche", "code_barres"]
    list_filter = ["archive"]


admin.site.register(Categorie)
admin.site.register(Unite)
