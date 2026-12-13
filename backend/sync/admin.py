from django.contrib import admin

from .models import Changement, OperationRecue


@admin.register(OperationRecue)
class OperationRecueAdmin(admin.ModelAdmin):
    list_display = ["received_at", "boutique", "membre", "type", "statut", "motif"]
    list_filter = ["statut", "type"]

    def has_change_permission(self, request, obj=None):
        return False


@admin.register(Changement)
class ChangementAdmin(admin.ModelAdmin):
    list_display = ["seq", "boutique", "entite", "entite_id", "operation", "version"]

    def has_change_permission(self, request, obj=None):
        return False
