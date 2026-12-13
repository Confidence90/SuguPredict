from drf_spectacular.utils import extend_schema, extend_schema_view
from rest_framework import mixins, serializers, viewsets
from rest_framework.routers import SimpleRouter

from boutiques.permissions import APermission
from commun.vues import VueBoutiqueMixin

from .models import LigneReception, Reception


class LigneReceptionLectureSerializer(serializers.ModelSerializer):
    produit_nom = serializers.CharField(source="produit.nom", read_only=True)

    class Meta:
        model = LigneReception
        fields = ["id", "produit", "produit_nom", "quantite", "prix_achat_unitaire"]


class ReceptionLectureSerializer(serializers.ModelSerializer):
    fournisseur_nom = serializers.CharField(source="fournisseur.nom", default=None, read_only=True)
    lignes = LigneReceptionLectureSerializer(many=True, read_only=True)

    class Meta:
        model = Reception
        fields = ["id", "fournisseur", "fournisseur_nom", "occurred_at", "total", "lignes"]


@extend_schema_view(
    list=extend_schema(summary="Réceptions", tags=["stock"]),
    retrieve=extend_schema(summary="Une réception", tags=["stock"]),
)
class ReceptionViewSet(
    VueBoutiqueMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet
):
    """SP-40 — Réceptions fournisseur ; la saisie passe par /sync/push."""

    queryset = Reception.objects.select_related("fournisseur").prefetch_related("lignes__produit")
    serializer_class = ReceptionLectureSerializer
    permission_classes = [APermission("receptions.enregistrer")]


routeur = SimpleRouter(trailing_slash=False)
routeur.register("receptions", ReceptionViewSet, basename="receptions")
urlpatterns = routeur.urls
