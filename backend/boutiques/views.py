from datetime import timedelta

from django.db import transaction
from django.utils import timezone
from drf_spectacular.utils import OpenApiResponse, extend_schema, extend_schema_view
from rest_framework import mixins, status, viewsets
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from audit.services import journaliser
from commun.erreurs import ErreurMetier
from commun.vues import VueBoutiqueMixin
from comptes.models import Appareil, Utilisateur
from comptes.serializers import UtilisateurSerializer
from sync.models import noter_changement

from .jetons import jetons_membre
from .models import Boutique, Membre, Role
from .permissions import APermission, EstMembre, permissions_du_role
from .pin import empreinte_pin
from .serializers import (
    AppareilSerializer,
    BoutiqueSerializer,
    CreationMembreSerializer,
    MembreResumeSerializer,
    MembreSerializer,
    MiseAJourMembreSerializer,
    MoiSerializer,
    PinSerializer,
)

DUREE_ESSAI = timedelta(days=30)


def dernier_numero_recu(membre):
    """Dernier reçu connu pour ce préfixe : un nouveau téléphone repart du compteur suivant."""
    from ventes.models import Vente

    return (
        Vente.objects.filter(boutique=membre.boutique, numero__startswith=f"{membre.prefixe_recu}-")
        .order_by("-numero")
        .values_list("numero", flat=True)
        .first()
    )


class CreationBoutiqueVue(APIView):
    """SP-11 — Une personne vérifiée crée sa boutique et en devient le gérant."""

    permission_classes = [IsAuthenticated]

    @extend_schema(
        request=BoutiqueSerializer,
        tags=["boutique"],
        responses={201: OpenApiResponse(description="Boutique, membre gérant, jetons")},
        summary="Créer une boutique",
    )
    @transaction.atomic
    def post(self, request):
        if not request.user.est_verifie:
            raise ErreurMetier(
                "Votre numéro doit être vérifié.",
                code="compte_non_verifie",
                statut=status.HTTP_403_FORBIDDEN,
            )
        donnees = BoutiqueSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        boutique = donnees.save(
            statut=Boutique.Statut.ESSAI, fin_essai=timezone.localdate() + DUREE_ESSAI
        )
        membre = Membre.creer(boutique, request.user, Role.GERANT)
        return Response(
            {
                "boutique": BoutiqueSerializer(boutique).data,
                "membre": MembreResumeSerializer(membre).data,
                "jetons": jetons_membre(membre),
            },
            status=status.HTTP_201_CREATED,
        )


class BoutiqueCouranteVue(APIView):
    """La boutique du jeton. Lecture : tout membre ; modification : gérant."""

    def get_permissions(self):
        if self.request.method in ("PATCH", "PUT"):
            return [APermission("boutique.modifier")()]
        return [EstMembre()]

    @extend_schema(responses=BoutiqueSerializer, tags=["boutique"], summary="Boutique courante")
    def get(self, request):
        return Response(BoutiqueSerializer(request.user.membre.boutique).data)

    @extend_schema(
        request=BoutiqueSerializer,
        responses=BoutiqueSerializer,
        tags=["boutique"],
        summary="Modifier la boutique",
    )
    @transaction.atomic
    def patch(self, request):
        boutique = request.user.membre.boutique
        donnees = BoutiqueSerializer(boutique, data=request.data, partial=True)
        donnees.is_valid(raise_exception=True)
        avant = {c: getattr(boutique, c) for c in donnees.validated_data}
        donnees.save()
        apres = {c: getattr(boutique, c) for c in avant}
        if avant != apres:
            journaliser(request.user.membre, "boutique.modifiee", boutique, avant, apres)
        return Response(donnees.data)


class MoiVue(APIView):
    """Profil, boutique, rôle et permissions : l'application masque ce qui est interdit (SP-13)."""

    permission_classes = [IsAuthenticated]

    @extend_schema(responses=MoiSerializer, tags=["boutique"], summary="Moi")
    def get(self, request):
        membre = getattr(request.user, "membre", None)
        return Response(
            {
                "utilisateur": UtilisateurSerializer(request.user).data,
                "boutique": BoutiqueSerializer(membre.boutique).data if membre else None,
                "membre": MembreResumeSerializer(membre).data if membre else None,
                "permissions": permissions_du_role(membre.role) if membre else [],
                "pin_defini": bool(membre and membre.pin_hache),
                "dernier_numero_recu": dernier_numero_recu(membre) if membre else None,
            }
        )


class PinVue(APIView):
    """SP-14 — La personne connectée choisit son code PIN à 4 chiffres."""

    permission_classes = [EstMembre]

    @extend_schema(
        request=PinSerializer,
        responses={204: None},
        tags=["boutique"],
        summary="Définir mon code PIN",
    )
    @transaction.atomic
    def post(self, request):
        donnees = PinSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        membre = request.user.membre
        membre.pin_hache = empreinte_pin(donnees.validated_data["pin"])
        membre.save(update_fields=["pin_hache"])
        journaliser(membre, "membre.pin_modifie", membre)
        noter_changement(membre.boutique, "membre", membre.pk)
        return Response(status=status.HTTP_204_NO_CONTENT)


@extend_schema_view(
    list=extend_schema(summary="Employés de la boutique", tags=["membres"]),
    retrieve=extend_schema(summary="Un employé", tags=["membres"]),
    create=extend_schema(
        summary="Ajouter un employé",
        tags=["membres"],
        request=CreationMembreSerializer,
        responses={201: MembreSerializer},
    ),
    partial_update=extend_schema(
        summary="Changer le rôle ou désactiver un employé",
        tags=["membres"],
        request=MiseAJourMembreSerializer,
        responses=MembreSerializer,
    ),
)
class MembreViewSet(
    VueBoutiqueMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.CreateModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    """SP-12, SP-15 — Gestion des employés, réservée au gérant."""

    queryset = Membre.objects.select_related("utilisateur").order_by("cree_le")
    serializer_class = MembreSerializer
    permission_classes = [APermission("membres.gerer")]
    http_method_names = ["get", "post", "patch", "head", "options"]

    @transaction.atomic
    def create(self, request, *args, **kwargs):
        donnees = CreationMembreSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data
        boutique = self.boutique_courante()

        utilisateur = d["utilisateur_existant"]
        if utilisateur is None:
            utilisateur = Utilisateur.objects.create_user(
                d["telephone"],
                d["mot_de_passe_provisoire"],
                nom_complet=d["nom_complet"],
                est_verifie=True,  # le gérant se porte garant de la personne qu'il ajoute
                doit_changer_mot_de_passe=True,
            )
        elif Membre.objects.filter(boutique=boutique, utilisateur=utilisateur).exists():
            raise ErreurMetier(
                "Cette personne fait déjà partie de la boutique.",
                code="deja_membre",
                statut=status.HTTP_409_CONFLICT,
            )

        membre = Membre.creer(boutique, utilisateur, d["role"])
        return Response(MembreSerializer(membre).data, status=status.HTTP_201_CREATED)

    @transaction.atomic
    def partial_update(self, request, *args, **kwargs):
        membre = self.get_object()
        donnees = MiseAJourMembreSerializer(membre, data=request.data, partial=True)
        donnees.is_valid(raise_exception=True)
        nouveau_role = donnees.validated_data.get("role", membre.role)
        reste_actif = donnees.validated_data.get("actif", membre.actif)

        perd_gerant = membre.role == Role.GERANT and (
            nouveau_role != Role.GERANT or not reste_actif
        )
        if perd_gerant:
            autres_gerants = (
                Membre.objects.select_for_update()
                .filter(boutique=membre.boutique, role=Role.GERANT, actif=True)
                .exclude(pk=membre.pk)
            )
            if not autres_gerants.exists():
                raise ErreurMetier(
                    "La boutique doit garder au moins un gérant actif.",
                    code="dernier_gerant",
                    statut=status.HTTP_409_CONFLICT,
                )

        avant = {"role": membre.role, "actif": membre.actif}
        if membre.actif and not reste_actif:
            membre.desactive_le = timezone.now()
        elif reste_actif:
            membre.desactive_le = None
        donnees.save(desactive_le=membre.desactive_le)
        noter_changement(membre.boutique, "membre", membre.pk)
        gerant = request.user.membre
        if avant["role"] != membre.role:
            role_avant, role_apres = {"role": avant["role"]}, {"role": membre.role}
            journaliser(gerant, "membre.role_modifie", membre, role_avant, role_apres)
        if avant["actif"] != membre.actif:
            action = "membre.reactive" if membre.actif else "membre.desactive"
            journaliser(gerant, action, membre, {"actif": avant["actif"]}, {"actif": membre.actif})
        return Response(MembreSerializer(membre).data)


class AppareilVue(APIView):
    """Enregistre ou met à jour le téléphone utilisé (préalable à la synchronisation)."""

    permission_classes = [EstMembre]

    @extend_schema(
        request=AppareilSerializer,
        responses={200: AppareilSerializer},
        tags=["boutique"],
        summary="Enregistrer cet appareil",
    )
    def post(self, request):
        donnees = AppareilSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data
        membre = request.user.membre

        appareil = Appareil.objects.filter(pk=d["id"]).first()
        if appareil and appareil.boutique_id != membre.boutique_id:
            raise ErreurMetier(
                "Cet appareil est rattaché à une autre boutique.",
                code="appareil_autre_boutique",
                statut=status.HTTP_409_CONFLICT,
            )
        if appareil and appareil.revoque:
            raise ErreurMetier(
                "Cet appareil a été révoqué.",
                code="appareil_revoque",
                statut=status.HTTP_403_FORBIDDEN,
            )
        if appareil is None:
            appareil = Appareil(pk=d["id"], boutique=membre.boutique)
        appareil.membre = membre
        appareil.modele = d.get("modele", appareil.modele)
        appareil.version_app = d.get("version_app", appareil.version_app)
        appareil.save()
        return Response(AppareilSerializer(appareil).data)
