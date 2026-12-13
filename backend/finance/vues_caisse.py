from drf_spectacular.utils import extend_schema, inline_serializer
from rest_framework import serializers
from rest_framework.response import Response
from rest_framework.views import APIView

from boutiques.permissions import APermission
from commun.periodes import lire_jour

from .caisse import ClotureSerializer, cloturer_caisse, rapport_caisse

RAPPORT_CAISSE = inline_serializer(
    "RapportCaisse",
    {
        "jour": serializers.DateField(),
        "ventes_nombre": serializers.IntegerField(),
        "ventes_total": serializers.IntegerField(),
        "ventes_annulees": serializers.IntegerField(),
        "ventes_comptant": serializers.IntegerField(),
        "ventes_mobile_money": serializers.IntegerField(),
        "ventes_autre": serializers.IntegerField(),
        "ventes_credit": serializers.IntegerField(),
        "remboursements_recus": serializers.IntegerField(),
        "remboursements_autres": serializers.IntegerField(),
        "depenses": serializers.IntegerField(),
        "solde_theorique": serializers.IntegerField(),
        "cloture": serializers.JSONField(allow_null=True),
        "modifie_depuis_cloture": serializers.BooleanField(),
        "avertissement": serializers.CharField(),
    },
)


class CaisseVue(APIView):
    """SP-53 — Calcul de caisse d'un jour (AAAA-MM-JJ) et clôture éventuelle."""

    permission_classes = [APermission("caisse.cloturer")]

    @extend_schema(summary="Rapport de caisse du jour", tags=["finance"], responses=RAPPORT_CAISSE)
    def get(self, request, jour):
        boutique = request.user.membre.boutique
        return Response(rapport_caisse(boutique, lire_jour(jour, boutique)))


class ClotureVue(APIView):
    permission_classes = [APermission("caisse.cloturer")]

    @extend_schema(
        summary="Clôturer la caisse",
        tags=["finance"],
        request=inline_serializer(
            "ClotureDemande",
            {
                "montant_compte": serializers.IntegerField(),
                "note": serializers.CharField(required=False),
            },
        ),
        responses=RAPPORT_CAISSE,
    )
    def post(self, request, jour):
        membre = request.user.membre
        donnees = {k: request.data[k] for k in ("montant_compte", "note") if k in request.data}
        cloturer_caisse(membre, {**donnees, "jour": jour})
        return Response(rapport_caisse(membre.boutique, lire_jour(jour, membre.boutique)))


__all__ = ["CaisseVue", "ClotureVue", "ClotureSerializer"]
