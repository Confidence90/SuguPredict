from django.db import transaction
from django.http import HttpResponse
from django.urls import path, re_path
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework.permissions import BasePermission
from rest_framework.response import Response
from rest_framework.views import APIView

from audit.services import journaliser
from boutiques.permissions import APermission, membre_courant, role_autorise
from commun.erreurs import ErreurMetier
from commun.periodes import lire_jour, lire_periode

from . import calculs, exports, previsions

PERIODE = [
    OpenApiParameter("du", str, description="AAAA-MM-JJ inclus (défaut : 30 jours avant `au`)"),
    OpenApiParameter("au", str, description="AAAA-MM-JJ inclus (défaut : aujourd'hui)"),
]


class VueRapport(APIView):
    permission_classes = [APermission("rapports.consulter")]

    @property
    def boutique(self):
        return self.request.user.membre.boutique

    def periode(self):
        return lire_periode(self.request.query_params, self.boutique)


class TableauDeBordVue(VueRapport):
    @extend_schema(
        summary="Tableau de bord du jour",
        tags=["rapports"],
        parameters=[OpenApiParameter("jour", str, description="AAAA-MM-JJ (défaut : aujourd'hui)")],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        jour = lire_jour(request.query_params.get("jour"), self.boutique)
        return Response(calculs.tableau_de_bord(self.boutique, jour))


class VentesVue(VueRapport):
    @extend_schema(
        summary="Ventes par période",
        tags=["rapports"],
        parameters=[*PERIODE, OpenApiParameter("pas", str, enum=list(calculs.PAS))],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        pas = request.query_params.get("pas", "jour")
        if pas not in calculs.PAS:
            raise ErreurMetier("Pas inconnu : jour, semaine ou mois.", "pas_invalide")
        du, au = self.periode()
        return Response(calculs.ventes_par_periode(self.boutique, du, au, pas))


class TopProduitsVue(VueRapport):
    @extend_schema(
        summary="Produits les plus vendus",
        tags=["rapports"],
        parameters=[*PERIODE, OpenApiParameter("limite", int, description="1 à 50, défaut 10")],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        try:
            limite = min(max(int(request.query_params.get("limite", 10)), 1), 50)
        except ValueError:
            limite = 10
        du, au = self.periode()
        return Response(calculs.top_produits(self.boutique, du, au, limite))


class MargesVue(VueRapport):
    @extend_schema(
        summary="Marge estimée par produit",
        tags=["rapports"],
        parameters=PERIODE,
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        du, au = self.periode()
        return Response(calculs.marges(self.boutique, du, au))


TYPES = {"csv": "text/csv; charset=utf-8", "pdf": "application/pdf"}


class ExportVue(APIView):
    permission_classes = [APermission("exports.generer")]

    @extend_schema(
        summary="Export CSV ou PDF",
        tags=["rapports"],
        parameters=PERIODE,
        responses={
            (200, "text/csv"): OpenApiTypes.BINARY,
            (200, "application/pdf"): OpenApiTypes.BINARY,
        },
    )
    def get(self, request, jeu, extension):
        membre = request.user.membre
        boutique = membre.boutique
        du, au = lire_periode(request.query_params, boutique)
        tableau = exports.construire(jeu, boutique, du, au)
        contenu = (
            exports.en_csv(tableau)
            if extension == "csv"
            else exports.en_pdf(tableau, boutique, du, au)
        )
        with transaction.atomic():
            journaliser(
                membre,
                "export.genere",
                boutique,
                apres={"jeu": jeu, "format": extension, "du": du.isoformat(), "au": au.isoformat()},
            )
        nom = f"{jeu}_{du:%Y%m%d}_{au:%Y%m%d}.{extension}"
        reponse = HttpResponse(contenu, content_type=TYPES[extension])
        reponse["Content-Disposition"] = f'attachment; filename="{nom}"'
        return reponse


class PeutPreparerCommandes(BasePermission):
    """Gérant, comptable (rapports) et magasinier (réceptions) préparent les commandes."""

    message = "Votre rôle ne permet pas cette action."

    def has_permission(self, request, view):
        membre = membre_courant(request)
        return membre is not None and (
            role_autorise(membre.role, "rapports.consulter")
            or role_autorise(membre.role, "receptions.enregistrer")
        )


class ReapprovisionnementVue(VueRapport):
    """Prévision de réapprovisionnement : quoi commander, combien, pour combien de jours."""

    permission_classes = [PeutPreparerCommandes]

    @extend_schema(
        summary="Prévision de réapprovisionnement",
        tags=["rapports"],
        parameters=[
            OpenApiParameter(
                "couverture", int, description="Jours de vente à couvrir après la livraison (1-60)"
            )
        ],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        brut = request.query_params.get("couverture", previsions.COUVERTURE_PAR_DEFAUT)
        try:
            couverture = int(brut)
        except (TypeError, ValueError):
            couverture = 0
        if not 1 <= couverture <= 60:
            raise ErreurMetier("Couverture entre 1 et 60 jours.", "couverture_invalide")
        return Response(previsions.reapprovisionnement(self.boutique, couverture))


urlpatterns = [
    path(
        "rapports/reapprovisionnement",
        ReapprovisionnementVue.as_view(),
        name="reapprovisionnement",
    ),
    path("rapports/tableau-de-bord", TableauDeBordVue.as_view(), name="tableau-de-bord"),
    path("rapports/ventes", VentesVue.as_view(), name="rapport-ventes"),
    path("rapports/top-produits", TopProduitsVue.as_view(), name="top-produits"),
    path("rapports/marges", MargesVue.as_view(), name="marges"),
    re_path(
        r"^exports/(?P<jeu>ventes|stock|depenses)\.(?P<extension>csv|pdf)$",
        ExportVue.as_view(),
        name="export",
    ),
]
