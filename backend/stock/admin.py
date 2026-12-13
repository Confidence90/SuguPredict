from django.contrib import admin

from .models import MouvementStock, StockProduit


@admin.register(MouvementStock)
class MouvementStockAdmin(admin.ModelAdmin):
    list_display = ["occurred_at", "produit", "type", "quantite", "cree_par"]
    list_filter = ["type"]

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


admin.site.register(StockProduit)
