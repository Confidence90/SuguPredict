from django.db import transaction
from django.db.models import F, Q
from django.http import HttpResponse
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from rest_framework import mixins, viewsets
from rest_framework.parsers import MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from audit.services import journaliser
from boutiques.permissions import APermission
from commun.erreurs import ErreurMetier
from commun.vues import VueBoutiqueMixin
from sync.models import noter_changement

from . import import_csv
from .models import Categorie, Produit, Unite
from .serializers import CategorieSerializer, ProduitSerializer, UniteSerializer
from .services import sauver_produit
from .texte import normaliser_recherche


class VueReferentiel(
    VueBoutiqueMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.CreateModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    """Lecture : tout membre. Écriture : gérant. Jamais de suppression : on archive.

    Chaque écriture incrémente la version et alimente le journal du pull.
    """

    entite = ""
    droit_lecture = "catalogue.consulter"
    droit_ecriture = "catalogue.modifier"
    http_method_names = ["get", "post", "patch", "head", "options"]

    def get_permissions(self):
        if self.request.method in ("POST", "PATCH"):
            return [APermission(self.droit_ecriture)()]
        return [APermission(self.droit_lecture)()]

    def get_queryset(self):
        qs = super().get_queryset()
        if self.action == "list" and self.request.query_params.get("archives") != "1":
            qs = qs.filter(archive=False)
        return qs

    @transaction.atomic
    def perform_create(self, serializer):
        objet = serializer.save(boutique=self.boutique_courante())
        noter_changement(objet.boutique, self.entite, objet.pk, version=objet.version)

    @transaction.atomic
    def perform_update(self, serializer):
        avant = serializer.instance
        etait_archive = avant.archive
        objet = serializer.save(version=avant.version + 1)
        if objet.archive and not etait_archive:
            journaliser(self.request.user.membre, f"{self.entite}.archive", objet)
        noter_changement(objet.boutique, self.entite, objet.pk, version=objet.version)


@extend_schema_view(
    list=extend_schema(summary="Catégories", tags=["catalogue"]),
    retrieve=extend_schema(summary="Une catégorie", tags=["catalogue"]),
    create=extend_schema(summary="Ajouter une catégorie", tags=["catalogue"]),
    partial_update=extend_schema(summary="Modifier ou archiver", tags=["catalogue"]),
)
class CategorieViewSet(VueReferentiel):
    """SP-20 — Catégories du catalogue."""

    queryset = Categorie.objects.all()
    serializer_class = CategorieSerializer
    entite = "categorie"


@extend_schema_view(
    list=extend_schema(summary="Unités", tags=["catalogue"]),
    retrieve=extend_schema(summary="Une unité", tags=["catalogue"]),
    create=extend_schema(summary="Ajouter une unité", tags=["catalogue"]),
    partial_update=extend_schema(summary="Modifier ou archiver", tags=["catalogue"]),
)
class UniteViewSet(VueReferentiel):
    """SP-20 — Unités de vente (pièce, paquet, kg…). Les unités courantes sont créées d'office."""

    queryset = Unite.objects.all()
    serializer_class = UniteSerializer
    entite = "unite"


@extend_schema_view(
    list=extend_schema(
        summary="Produits",
        tags=["catalogue"],
        parameters=[
            OpenApiParameter("q", OpenApiTypes.STR, description="Nom ou code-barres"),
            OpenApiParameter("categorie", OpenApiTypes.UUID),
            OpenApiParameter("sous_seuil", OpenApiTypes.BOOL),
            OpenApiParameter("archives", OpenApiTypes.BOOL, description="Inclure les archivés"),
        ],
    ),
    retrieve=extend_schema(summary="Un produit", tags=["catalogue"]),
    create=extend_schema(summary="Ajouter un produit", tags=["catalogue"]),
    partial_update=extend_schema(summary="Modifier, changer le prix, archiver", tags=["catalogue"]),
)
class ProduitViewSet(VueReferentiel):
    """SP-21, SP-22, SP-24 — Produits. Un changement de prix est inscrit au journal d'audit."""

    queryset = Produit.objects.select_related("stock", "unite", "categorie")
    serializer_class = ProduitSerializer
    entite = "produit"

    def get_queryset(self):
        qs = super().get_queryset()
        if self.action != "list":
            return qs
        p = self.request.query_params
        if q := normaliser_recherche(p.get("q", "")):
            qs = qs.filter(Q(nom_recherche__contains=q) | Q(code_barres=q))
        if categorie := p.get("categorie"):
            qs = qs.filter(categorie_id=categorie)
        if p.get("sous_seuil") in ("1", "true"):
            qs = qs.filter(Q(stock__quantite__lte=F("seuil_minimum")) | Q(stock__isnull=True))
        return qs

    def perform_create(self, serializer):
        sauver_produit(self.request.user.membre, serializer)

    def perform_update(self, serializer):
        sauver_produit(self.request.user.membre, serializer)


class ImportVue(APIView):
    """SP-23 — Import d'un fichier CSV (`fichier`) ; `essai=1` valide sans rien enregistrer."""

    permission_classes = [APermission("catalogue.modifier")]
    parser_classes = [MultiPartParser]

    @extend_schema(
        summary="Importer le catalogue (CSV)",
        tags=["catalogue"],
        parameters=[OpenApiParameter("essai", OpenApiTypes.BOOL, description="Essai à blanc")],
        request={
            "multipart/form-data": {
                "type": "object",
                "properties": {"fichier": {"type": "string", "format": "binary"}},
            }
        },
        responses=OpenApiTypes.OBJECT,
    )
    def post(self, request):
        fichier = request.FILES.get("fichier")
        if fichier is None:
            raise ErreurMetier("Joignez le fichier CSV.", "fichier_manquant")
        if fichier.size > import_csv.TAILLE_MAX:
            raise ErreurMetier("Fichier trop gros (1 Mo au plus).", "fichier_trop_gros")
        essai = request.query_params.get("essai") in ("1", "true")
        return Response(import_csv.importer(request.user.membre, fichier.read(), essai=essai))


class ModeleImportVue(APIView):
    permission_classes = [APermission("catalogue.modifier")]

    @extend_schema(summary="Modèle CSV d'import", tags=["catalogue"], responses=OpenApiTypes.BINARY)
    def get(self, request):
        reponse = HttpResponse(import_csv.modele_csv(), content_type="text/csv; charset=utf-8")
        reponse["Content-Disposition"] = 'attachment; filename="modele-catalogue.csv"'
        return reponse
