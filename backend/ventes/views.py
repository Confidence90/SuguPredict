from django.db import transaction
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from rest_framework import mixins, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import BasePermission
from rest_framework.response import Response

from boutiques.permissions import APermission, membre_courant, role_autorise
from commun.vues import VueBoutiqueMixin

from .models import Vente
from .serializers import MotifSerializer, VenteLectureSerializer
from .services import annuler_vente


class PeutVoirVentes(BasePermission):
    """Gérant et comptable voient toutes les ventes ; le caissier, seulement les siennes."""

    message = "Votre rôle ne permet pas de consulter les ventes."

    def has_permission(self, request, view):
        membre = membre_courant(request)
        return membre is not None and (
            role_autorise(membre.role, "rapports.consulter")
            or role_autorise(membre.role, "ventes.enregistrer")
        )


@extend_schema_view(
    list=extend_schema(
        summary="Ventes",
        tags=["ventes"],
        parameters=[
            OpenApiParameter("du", OpenApiTypes.DATE),
            OpenApiParameter("au", OpenApiTypes.DATE),
            OpenApiParameter("statut", OpenApiTypes.STR, enum=["validee", "annulee"]),
            OpenApiParameter("caissier", OpenApiTypes.UUID),
        ],
    ),
    retrieve=extend_schema(summary="Une vente", tags=["ventes"]),
)
class VenteViewSet(
    VueBoutiqueMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet
):
    """SP-34, SP-35, M10 — Historique des ventes et annulation par le gérant."""

    queryset = Vente.objects.select_related("cree_par__utilisateur", "client").prefetch_related(
        "lignes", "reglements"
    )
    serializer_class = VenteLectureSerializer
    permission_classes = [PeutVoirVentes]

    def get_queryset(self):
        qs = super().get_queryset()
        membre = self.request.user.membre
        if not role_autorise(membre.role, "rapports.consulter"):
            qs = qs.filter(cree_par=membre)
        p = self.request.query_params
        if du := p.get("du"):
            qs = qs.filter(occurred_at__date__gte=du)
        if au := p.get("au"):
            qs = qs.filter(occurred_at__date__lte=au)
        if statut := p.get("statut"):
            qs = qs.filter(statut=statut)
        if caissier := p.get("caissier"):
            qs = qs.filter(cree_par_id=caissier)
        return qs

    @extend_schema(
        request=MotifSerializer,
        responses=VenteLectureSerializer,
        tags=["ventes"],
        summary="Annuler une vente",
    )
    @action(
        detail=True,
        methods=["post"],
        url_path="annulation",
        permission_classes=[APermission("ventes.annuler")],
    )
    @transaction.atomic
    def annulation(self, request, pk=None):
        vente = self.get_object()
        motif = MotifSerializer(data=request.data)
        motif.is_valid(raise_exception=True)
        vente, _ = annuler_vente(
            request.user.membre, {"vente_id": str(vente.pk), **motif.validated_data}
        )
        return Response(VenteLectureSerializer(vente).data)
