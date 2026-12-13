from django.urls import path
from drf_spectacular.utils import OpenApiParameter, extend_schema, extend_schema_view
from rest_framework import generics, serializers
from rest_framework.response import Response
from rest_framework.views import APIView

from boutiques.models import Membre
from boutiques.permissions import APermission
from commun.periodes import bornes, lire_jour

from .models import JournalAudit

LIBELLES = {
    "boutique.modifiee": "Boutique modifiée",
    "membre.role_modifie": "Rôle modifié",
    "membre.desactive": "Employé désactivé",
    "membre.reactive": "Employé réactivé",
    "membre.pin_modifie": "Code PIN modifié",
    "produit.prix_modifie": "Prix modifié",
    "produit.archive": "Produit retiré",
    "client.archive": "Client retiré",
    "fournisseur.archive": "Fournisseur retiré",
    "vente.annulee": "Vente annulée",
    "vente.prix_different": "Prix modifié au comptoir",
    "vente.remise_hors_plafond": "Remise au-delà du plafond",
    "stock.ajuste": "Stock ajusté",
    "inventaire.valide": "Inventaire validé",
    "client.plafond_depasse": "Plafond de crédit dépassé",
    "client.solde_negatif": "Remboursement au-delà de la dette",
    "depense.modifiee": "Dépense modifiée",
    "depense.archivee": "Dépense supprimée",
    "caisse.cloturee": "Caisse clôturée",
    "caisse.cloture_remplacee": "Clôture de caisse remplacée",
    "export.genere": "Export généré",
    "sync.conflit": "Conflit entre téléphones",
    "plateforme.boutique_suspendue": "Boutique suspendue (support)",
    "plateforme.boutique_reactivee": "Boutique réactivée (support)",
    "plateforme.acces_gerant_reinitialise": "Accès du gérant réinitialisé (support)",
    "plateforme.abonnement_modifie": "Abonnement modifié (support)",
}


def libelle(action: str) -> str:
    return LIBELLES.get(action, action)


class EntreeAuditSerializer(serializers.ModelSerializer):
    libelle = serializers.SerializerMethodField()
    auteur = serializers.CharField(source="membre.utilisateur.nom_complet", default=None)
    role = serializers.CharField(source="membre.role", default=None)

    class Meta:
        model = JournalAudit
        fields = [
            "id",
            "action",
            "libelle",
            "membre",
            "auteur",
            "role",
            "appareil_id",
            "objet_type",
            "objet_id",
            "avant",
            "apres",
            "occurred_at",
            "received_at",
        ]
        read_only_fields = fields

    def get_libelle(self, objet) -> str:
        return libelle(objet.action)


@extend_schema_view(
    get=extend_schema(
        summary="Journal d'audit",
        tags=["audit"],
        parameters=[
            OpenApiParameter("membre", str, description="Identifiant du membre"),
            OpenApiParameter(
                "action", str, description="Action exacte, ou préfixe suivi de « . » (ex. vente.)"
            ),
            OpenApiParameter("du", str, description="AAAA-MM-JJ inclus"),
            OpenApiParameter("au", str, description="AAAA-MM-JJ inclus"),
            OpenApiParameter("objet", str, description="Identifiant de l'objet concerné"),
        ],
    )
)
class JournalVue(generics.ListAPIView):
    """SP-81 — Consultation du journal, du plus récent au plus ancien. Aucune modification."""

    serializer_class = EntreeAuditSerializer
    permission_classes = [APermission("audit.consulter")]

    def get_queryset(self):
        boutique = self.request.user.membre.boutique
        p = self.request.query_params
        qs = JournalAudit.objects.filter(boutique=boutique).select_related("membre__utilisateur")
        if membre := p.get("membre"):
            qs = qs.filter(membre_id=membre)
        if action := p.get("action"):
            qs = (
                qs.filter(action__startswith=action)
                if action.endswith(".")
                else qs.filter(action=action)
            )
        if objet := p.get("objet"):
            qs = qs.filter(objet_id=objet)
        if p.get("du"):
            du = lire_jour(p["du"], boutique, "du")
            qs = qs.filter(occurred_at__gte=bornes(boutique, du, du)[0])
        if p.get("au"):
            au = lire_jour(p["au"], boutique, "au")
            qs = qs.filter(occurred_at__lt=bornes(boutique, au, au)[1])
        return qs.order_by("-occurred_at", "-received_at")


class ActionsVue(APIView):
    """Actions présentes dans le journal de la boutique, pour le filtre de la console."""

    permission_classes = [APermission("audit.consulter")]

    @extend_schema(
        summary="Actions du journal",
        tags=["audit"],
        responses=serializers.ListSerializer(
            child=serializers.DictField(child=serializers.CharField())
        ),
    )
    def get(self, request):
        actions = (
            JournalAudit.objects.filter(boutique=request.user.membre.boutique)
            .values_list("action", flat=True)
            .distinct()
            .order_by("action")
        )
        return Response([{"action": a, "libelle": libelle(a)} for a in actions])


class MembresJournalVue(APIView):
    """Employés présents dans le journal, pour le filtre « par employé » (gérant, comptable)."""

    permission_classes = [APermission("audit.consulter")]

    @extend_schema(
        summary="Auteurs du journal",
        tags=["audit"],
        responses=serializers.ListSerializer(
            child=serializers.DictField(child=serializers.CharField())
        ),
    )
    def get(self, request):
        boutique = request.user.membre.boutique
        membres = Membre.objects.filter(boutique=boutique).select_related("utilisateur")
        return Response(
            [
                {"id": str(m.pk), "nom": m.utilisateur.nom_complet, "role": m.role}
                for m in membres.order_by("utilisateur__nom_complet")
            ]
        )


urlpatterns = [
    path("audit", JournalVue.as_view(), name="audit"),
    path("audit/actions", ActionsVue.as_view(), name="audit-actions"),
    path("audit/membres", MembresJournalVue.as_view(), name="audit-membres"),
]
