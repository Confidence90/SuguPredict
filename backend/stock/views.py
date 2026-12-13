from decimal import ROUND_HALF_UP, Decimal

from django.db import transaction
from django.shortcuts import get_object_or_404
from django.urls import path
from drf_spectacular.utils import OpenApiResponse, extend_schema, extend_schema_view
from rest_framework import generics, mixins, serializers, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import BasePermission
from rest_framework.response import Response
from rest_framework.routers import SimpleRouter
from rest_framework.views import APIView

from boutiques.permissions import APermission, EstMembre, role_autorise
from catalogue.models import Produit
from commun.vues import VueBoutiqueMixin

from .ajustements import ecarts, valider_inventaire
from .models import Inventaire, LigneReception, MouvementStock, Reception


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


def _arrondi(valeur: Decimal) -> int:
    return int(valeur.quantize(Decimal("1"), rounding=ROUND_HALF_UP))


class LigneStockSerializer(serializers.Serializer):
    produit = serializers.UUIDField()
    nom = serializers.CharField()
    categorie = serializers.UUIDField(allow_null=True)
    unite = serializers.CharField()
    quantite = serializers.DecimalField(max_digits=12, decimal_places=3)
    seuil_minimum = serializers.DecimalField(max_digits=12, decimal_places=3)
    sous_seuil = serializers.BooleanField()
    a_commander = serializers.DecimalField(max_digits=12, decimal_places=3)
    prix_achat_moyen = serializers.IntegerField()
    valeur = serializers.IntegerField()


class ValeurCategorieSerializer(serializers.Serializer):
    categorie = serializers.UUIDField(allow_null=True)
    nom = serializers.CharField()
    valeur = serializers.IntegerField()


class StockReponseSerializer(serializers.Serializer):
    valeur_totale = serializers.IntegerField()
    par_categorie = ValeurCategorieSerializer(many=True)
    sous_seuil = serializers.IntegerField()
    produits = LigneStockSerializer(many=True)
    avertissement = serializers.CharField()


class StockVue(APIView):
    """SP-44, SP-45 — État du stock : produits sous le seuil en premier (liste à commander),
    valeur au prix d'achat moyen, totale et par catégorie."""

    permission_classes = [APermission("catalogue.consulter")]

    @extend_schema(
        summary="État et valeur du stock", tags=["stock"], responses=StockReponseSerializer
    )
    def get(self, request):
        produits = (
            Produit.objects.filter(boutique=request.user.membre.boutique, archive=False)
            .select_related("categorie", "unite", "stock")
            .order_by("nom")
        )
        lignes, par_categorie, total = [], {}, 0
        for p in produits:
            quantite = p.stock.quantite if hasattr(p, "stock") else Decimal("0")
            valeur = _arrondi(max(quantite, Decimal("0")) * p.prix_achat_moyen)
            total += valeur
            cle = str(p.categorie_id) if p.categorie_id else None
            cat = par_categorie.setdefault(
                cle,
                {
                    "categorie": cle,
                    "nom": p.categorie.nom if p.categorie_id else "Sans catégorie",
                    "valeur": 0,
                },
            )
            cat["valeur"] += valeur
            sous_seuil = p.seuil_minimum > 0 and quantite <= p.seuil_minimum
            lignes.append(
                {
                    "produit": str(p.pk),
                    "nom": p.nom,
                    "categorie": cle,
                    "unite": p.unite.code,
                    "quantite": f"{quantite:.3f}",
                    "seuil_minimum": f"{p.seuil_minimum:.3f}",
                    "sous_seuil": sous_seuil,
                    "a_commander": f"{max(p.seuil_minimum - quantite, Decimal('0')):.3f}"
                    if sous_seuil
                    else "0.000",
                    "prix_achat_moyen": p.prix_achat_moyen,
                    "valeur": valeur,
                }
            )
        lignes.sort(key=lambda lg: not lg["sous_seuil"])
        return Response(
            {
                "valeur_totale": total,
                "par_categorie": sorted(par_categorie.values(), key=lambda c: -c["valeur"]),
                "sous_seuil": sum(lg["sous_seuil"] for lg in lignes),
                "produits": lignes,
                "avertissement": "Valeur au prix d'achat moyen ; un stock négatif vaut zéro.",
            }
        )


class PeutVoirMouvements(BasePermission):
    message = "Votre rôle ne permet pas de voir l'historique du stock."

    def has_permission(self, request, view):
        membre = getattr(request.user, "membre", None)
        return membre is not None and (
            role_autorise(membre.role, "stock.ajuster")
            or role_autorise(membre.role, "rapports.consulter")
        )


class MouvementSerializer(serializers.ModelSerializer):
    auteur = serializers.CharField(
        source="cree_par.utilisateur.nom_complet", default=None, read_only=True
    )

    class Meta:
        model = MouvementStock
        fields = ["id", "type", "quantite", "motif", "note", "auteur", "occurred_at"]
        read_only_fields = fields


@extend_schema(summary="Historique des mouvements d'un produit", tags=["stock"])
class MouvementsVue(generics.ListAPIView):
    """SP-43 — Ventes, réceptions, ajustements, inventaires, annulations, du plus récent au plus
    ancien, avec leur auteur."""

    serializer_class = MouvementSerializer
    permission_classes = [EstMembre, PeutVoirMouvements]

    def get_queryset(self):
        produit = get_object_or_404(
            Produit, boutique=self.request.user.membre.boutique, pk=self.kwargs["pk"]
        )
        return (
            MouvementStock.objects.filter(produit=produit)
            .select_related("cree_par__utilisateur")
            .order_by("-occurred_at", "-received_at")
        )


class InventaireSerializer(serializers.ModelSerializer):
    cree_par_nom = serializers.CharField(source="cree_par.utilisateur.nom_complet", read_only=True)
    valide_par_nom = serializers.CharField(
        source="valide_par.utilisateur.nom_complet", default=None, read_only=True
    )
    nombre_lignes = serializers.IntegerField(source="lignes.count", read_only=True)

    class Meta:
        model = Inventaire
        fields = [
            "id",
            "statut",
            "categories",
            "cree_par_nom",
            "valide_par_nom",
            "commence_le",
            "valide_le",
            "nombre_lignes",
        ]
        read_only_fields = fields


@extend_schema_view(
    list=extend_schema(summary="Inventaires", tags=["stock"]),
    retrieve=extend_schema(summary="Un inventaire, avec ses écarts", tags=["stock"]),
)
class InventaireViewSet(
    VueBoutiqueMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet
):
    """SP-42 — Le comptage arrive par /sync/push (`inventaire.compter`) ; le gérant voit les
    écarts en quantité et en FCFA, puis valide."""

    queryset = Inventaire.objects.select_related(
        "cree_par__utilisateur", "valide_par__utilisateur"
    ).prefetch_related("categories")
    serializer_class = InventaireSerializer
    permission_classes = [APermission("inventaires.compter")]

    def retrieve(self, request, *args, **kwargs):
        inventaire = self.get_object()
        lignes = ecarts(inventaire)
        return Response(
            {
                **self.get_serializer(inventaire).data,
                "lignes": lignes,
                "valeur_ecarts": sum(lg["valeur_ecart"] for lg in lignes),
            }
        )

    @extend_schema(
        summary="Valider l'inventaire : les écarts deviennent des mouvements",
        tags=["stock"],
        request=None,
        responses={200: OpenApiResponse(description="Inventaire validé, avec ses écarts")},
    )
    @action(
        detail=True,
        methods=["post"],
        url_path="validation",
        permission_classes=[APermission("inventaires.valider")],
    )
    def validation(self, request, pk=None):
        self.get_object()
        with transaction.atomic():
            valider_inventaire(request.user.membre, pk)
        return self.retrieve(request, pk=pk)


routeur = SimpleRouter(trailing_slash=False)
routeur.register("receptions", ReceptionViewSet, basename="receptions")
routeur.register("inventaires", InventaireViewSet, basename="inventaires")
urlpatterns = [
    path("stock", StockVue.as_view(), name="stock"),
    path("produits/<uuid:pk>/mouvements", MouvementsVue.as_view(), name="produit-mouvements"),
    *routeur.urls,
]
