from drf_spectacular.utils import extend_schema, extend_schema_view
from rest_framework.routers import SimpleRouter

from catalogue.views import VueReferentiel

from .models import Client, Fournisseur
from .serializers import ClientSerializer, FournisseurSerializer


class VueTiers(VueReferentiel):
    """La console envoie l'état complet ; la version de base ne sert qu'au téléphone."""

    def perform_create(self, serializer):
        serializer.validated_data.pop("version_base", None)
        super().perform_create(serializer)

    def perform_update(self, serializer):
        serializer.validated_data.pop("version_base", None)
        super().perform_update(serializer)


@extend_schema_view(
    list=extend_schema(summary="Clients", tags=["tiers"]),
    retrieve=extend_schema(summary="Un client", tags=["tiers"]),
    create=extend_schema(summary="Ajouter un client", tags=["tiers"]),
    partial_update=extend_schema(summary="Modifier un client", tags=["tiers"]),
)
class ClientViewSet(VueTiers):
    """SP-33, SP-51 — Clients à crédit. `?debiteurs=1` : débiteurs par montant dû ;
    `&tri=anciennete` : la dette la plus ancienne d'abord."""

    queryset = Client.objects.all()
    serializer_class = ClientSerializer
    entite = "client"
    droit_lecture = droit_ecriture = "ventes.credit"

    def get_queryset(self):
        qs = super().get_queryset()
        p = self.request.query_params
        if self.action == "list" and p.get("debiteurs") == "1":
            # SP-51 : par montant dû (défaut) ou par ancienneté de la dette.
            ordre = ["dette_depuis", "-solde_du"] if p.get("tri") == "anciennete" else ["-solde_du"]
            qs = qs.filter(solde_du__gt=0).order_by(*ordre)
        return qs


@extend_schema_view(
    list=extend_schema(summary="Fournisseurs", tags=["tiers"]),
    retrieve=extend_schema(summary="Un fournisseur", tags=["tiers"]),
    create=extend_schema(summary="Ajouter un fournisseur", tags=["tiers"]),
    partial_update=extend_schema(summary="Modifier un fournisseur", tags=["tiers"]),
)
class FournisseurViewSet(VueTiers):
    """SP-46 — Fournisseurs, avec leur délai de livraison habituel."""

    queryset = Fournisseur.objects.all()
    serializer_class = FournisseurSerializer
    entite = "fournisseur"
    droit_lecture = droit_ecriture = "fournisseurs.gerer"


routeur = SimpleRouter(trailing_slash=False)
routeur.register("clients", ClientViewSet, basename="clients")
routeur.register("fournisseurs", FournisseurViewSet, basename="fournisseurs")
