from django.db import transaction
from django.db.models import F, Q
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from rest_framework import mixins, viewsets

from audit.services import journaliser
from boutiques.permissions import APermission, role_autorise
from commun.erreurs import ErreurMetier
from commun.vues import VueBoutiqueMixin
from stock.models import MouvementStock
from stock.services import ajouter_mouvement, initialiser_stock
from sync.models import noter_changement

from .models import Categorie, Produit, Unite
from .serializers import CategorieSerializer, ProduitSerializer, UniteSerializer
from .texte import normaliser_recherche

CHAMPS_PRIX = ("prix_vente", "prix_achat_moyen")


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

    @transaction.atomic
    def perform_create(self, serializer):
        stock_initial = serializer.validated_data.pop("stock_initial", None)
        serializer.validated_data.pop("version_base", None)
        super().perform_create(serializer)
        produit = serializer.instance
        membre = self.request.user.membre
        if stock_initial:
            ajouter_mouvement(
                produit, MouvementStock.Type.STOCK_INITIAL, stock_initial, membre=membre
            )
        else:
            initialiser_stock(produit)

    @transaction.atomic
    def perform_update(self, serializer):
        membre = self.request.user.membre
        produit = Produit.objects.select_for_update().get(pk=serializer.instance.pk)
        serializer.instance = produit
        d = serializer.validated_data
        version_base = d.pop("version_base", None)

        prix_avant = {c: getattr(produit, c) for c in CHAMPS_PRIX}
        prix_apres = {c: d.get(c, prix_avant[c]) for c in CHAMPS_PRIX}
        if prix_apres != prix_avant and not role_autorise(membre.role, "prix.modifier"):
            raise ErreurMetier(
                "Votre rôle ne permet pas de changer un prix.", "permission_refusee", 403
            )

        if version_base is not None and version_base != produit.version:
            journaliser(
                membre,
                "sync.conflit",
                produit,
                avant={"version": produit.version},
                apres={"version_base": version_base, **_serialisable(d)},
            )
        super().perform_update(serializer)
        if prix_apres != prix_avant:
            journaliser(membre, "produit.prix_modifie", produit, avant=prix_avant, apres=prix_apres)


def _serialisable(donnees):
    return {k: (str(v.pk) if hasattr(v, "pk") else str(v)) for k, v in donnees.items()}
