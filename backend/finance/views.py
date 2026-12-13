from django.urls import path
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from rest_framework import mixins, serializers, viewsets
from rest_framework.routers import SimpleRouter

from boutiques.permissions import APermission
from commun.vues import VueBoutiqueMixin

from .models import Depense, Remboursement


class DepenseLectureSerializer(serializers.ModelSerializer):
    auteur = serializers.CharField(source="cree_par.utilisateur.nom_complet", read_only=True)

    class Meta:
        model = Depense
        fields = ["id", "categorie", "montant", "date", "note", "archive", "auteur", "version"]
        read_only_fields = fields


class RemboursementLectureSerializer(serializers.ModelSerializer):
    client_nom = serializers.CharField(source="client.nom", read_only=True)
    auteur = serializers.CharField(source="cree_par.utilisateur.nom_complet", read_only=True)

    class Meta:
        model = Remboursement
        fields = [
            "id",
            "client",
            "client_nom",
            "montant",
            "mode",
            "solde_apres",
            "auteur",
            "occurred_at",
        ]
        read_only_fields = fields


PERIODE = [
    OpenApiParameter("du", str, description="AAAA-MM-JJ inclus"),
    OpenApiParameter("au", str, description="AAAA-MM-JJ inclus"),
]


@extend_schema_view(
    list=extend_schema(summary="Dépenses", tags=["finance"], parameters=PERIODE),
    retrieve=extend_schema(summary="Une dépense", tags=["finance"]),
)
class DepenseViewSet(
    VueBoutiqueMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet
):
    """SP-50 — Lecture des dépenses ; la saisie passe par /sync/push (`depense.enregistrer`)."""

    queryset = Depense.objects.select_related("cree_par__utilisateur")
    serializer_class = DepenseLectureSerializer
    permission_classes = [APermission("depenses.enregistrer")]

    def get_queryset(self):
        qs = super().get_queryset()
        p = self.request.query_params
        if p.get("archives") != "1":
            qs = qs.filter(archive=False)
        if du := p.get("du"):
            qs = qs.filter(date__gte=du)
        if au := p.get("au"):
            qs = qs.filter(date__lte=au)
        return qs


@extend_schema_view(
    list=extend_schema(
        summary="Remboursements",
        tags=["finance"],
        parameters=[OpenApiParameter("client", str, description="Identifiant du client")],
    ),
)
class RemboursementViewSet(VueBoutiqueMixin, mixins.ListModelMixin, viewsets.GenericViewSet):
    """SP-52 — Historique des remboursements ; la saisie passe par /sync/push."""

    queryset = Remboursement.objects.select_related("client", "cree_par__utilisateur")
    serializer_class = RemboursementLectureSerializer
    permission_classes = [APermission("remboursements.enregistrer")]

    def get_queryset(self):
        qs = super().get_queryset()
        if client := self.request.query_params.get("client"):
            qs = qs.filter(client_id=client)
        return qs


routeur = SimpleRouter(trailing_slash=False)
routeur.register("depenses", DepenseViewSet, basename="depenses")
routeur.register("remboursements", RemboursementViewSet, basename="remboursements")
from .vues_caisse import CaisseVue, ClotureVue  # noqa: E402

urlpatterns = routeur.urls + [
    path("caisse/<str:jour>", CaisseVue.as_view(), name="caisse"),
    path("caisse/<str:jour>/cloture", ClotureVue.as_view(), name="caisse-cloture"),
]
