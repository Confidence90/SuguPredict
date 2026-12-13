from django.contrib import admin

from .models import Boutique, Membre


class MembreEnLigne(admin.TabularInline):
    model = Membre
    extra = 0
    fields = ("utilisateur", "role", "actif", "prefixe_recu")
    readonly_fields = ("prefixe_recu",)


@admin.register(Boutique)
class BoutiqueAdmin(admin.ModelAdmin):
    list_display = ("nom", "statut", "fin_essai", "cree_le")
    list_filter = ("statut",)
    search_fields = ("nom", "telephone")
    inlines = [MembreEnLigne]
