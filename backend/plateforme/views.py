"""SP-90 à SP-92, SP-100 — Espace admin plateforme (jeton utilisateur, double authentification)."""

import csv
import io
from datetime import timedelta

from django.db.models import Count, Max, OuterRef, Q, Subquery, Sum
from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from django.urls import path
from django.utils import timezone
from drf_spectacular.types import OpenApiTypes
from drf_spectacular.utils import OpenApiParameter, extend_schema, inline_serializer
from rest_framework import serializers
from rest_framework.permissions import BasePermission
from rest_framework.response import Response
from rest_framework.views import APIView

from boutiques.models import Boutique, Membre, Role
from commun.erreurs import ErreurMetier
from commun.periodes import lire_jour
from comptes.models import Appareil, Utilisateur
from ventes.models import Vente

from . import services, usage
from .models import Abonnement


class EstAdminPlateforme(BasePermission):
    """Admin plateforme dont la double authentification est active (SP-83)."""

    message = "Réservé aux admins plateforme."

    def has_permission(self, request, view):
        u = request.user
        return bool(
            u and u.is_authenticated and u.est_admin_plateforme and u.is_active and u.mfa_active
        )


class VuePlateforme(APIView):
    permission_classes = [EstAdminPlateforme]

    def boutique(self, boutique_id):
        return get_object_or_404(Boutique, pk=boutique_id)


def _etat_boutique(b, abonnement=None) -> dict:
    abonnement = abonnement or getattr(b, "abonnement", None)
    aujourd_hui = timezone.localdate()
    return {
        "id": str(b.pk),
        "nom": b.nom,
        "telephone": b.telephone,
        "statut": b.statut,
        "cree_le": b.cree_le,
        "fin_essai": b.fin_essai,
        "jours_restants_essai": (b.fin_essai - aujourd_hui).days
        if b.fin_essai and b.statut == Boutique.Statut.ESSAI
        else None,
        "abonnement": {
            "statut": abonnement.statut if abonnement else Abonnement.Statut.ESSAI,
            "formule": abonnement.formule if abonnement else "",
            "fin": abonnement.fin if abonnement else None,
            "note": abonnement.note if abonnement else "",
        },
        "gerant": next(
            (
                {"nom": m.utilisateur.nom_complet, "telephone": m.utilisateur.telephone}
                for m in sorted(b.membres.all(), key=lambda m: m.cree_le)
                if m.role == Role.GERANT and m.actif
            ),
            None,
        ),
        "membres_actifs": b.nb_membres or 0,
        "derniere_synchro": b.derniere_synchro,
        "ventes_7j": {"nombre": b.ventes_7j or 0, "total": b.total_7j or 0},
        "derniere_vente": b.derniere_vente,
        "jours_sans_vente": services.jours_sans_vente(b, b.derniere_vente),
    }


def _sous_requete(qs, valeur):
    return Subquery(qs.values("boutique").annotate(v=valeur).values("v")[:1])


def _boutiques():
    """Boutiques avec leurs compteurs, en sous-requêtes pour que les jointures ne gonflent pas
    les sommes."""
    depuis = timezone.now() - timedelta(days=7)
    ventes = Vente.objects.filter(
        boutique=OuterRef("pk"), statut=Vente.Statut.VALIDEE, occurred_at__gte=depuis
    )
    return (
        Boutique.objects.select_related("abonnement")
        .prefetch_related("membres__utilisateur")
        .annotate(
            nb_membres=_sous_requete(
                Membre.objects.filter(boutique=OuterRef("pk"), actif=True), Count("id")
            ),
            derniere_synchro=_sous_requete(
                Appareil.objects.filter(boutique=OuterRef("pk")), Max("derniere_synchro")
            ),
            ventes_7j=_sous_requete(ventes, Count("id")),
            total_7j=_sous_requete(ventes, Sum("total_net")),
            derniere_vente=_sous_requete(
                Vente.objects.filter(boutique=OuterRef("pk"), statut=Vente.Statut.VALIDEE),
                Max("occurred_at"),
            ),
        )
    )


class BoutiquesVue(VuePlateforme):
    @extend_schema(
        summary="État des boutiques",
        operation_id="plateforme_boutiques_list",
        tags=["plateforme"],
        parameters=[
            OpenApiParameter("q", str, description="Nom ou téléphone"),
            OpenApiParameter("statut", str, enum=[s.value for s in Boutique.Statut]),
        ],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        p = request.query_params
        ids = Boutique.objects.all()
        if q := p.get("q"):
            ids = ids.filter(
                Q(nom__icontains=q)
                | Q(telephone__icontains=q)
                | Q(membres__utilisateur__telephone__icontains=q)
            )
        if statut := p.get("statut"):
            ids = ids.filter(statut=statut)
        # Annotations calculées à part : les filtres sur les membres fausseraient les sommes.
        boutiques = _boutiques().filter(pk__in=ids.values("pk")).order_by("-cree_le")
        return Response(
            {
                "resultats": [_etat_boutique(b) for b in boutiques],
                "essais_bientot_finis": [
                    {"id": str(b.pk), "nom": b.nom, "fin_essai": b.fin_essai}
                    for b in services.essais_bientot_finis()
                ],
                "a_relancer": [
                    {
                        "id": str(b.pk),
                        "nom": b.nom,
                        "gerant": etat["gerant"],
                        "jours_sans_vente": etat["jours_sans_vente"],
                    }
                    for b in services.a_relancer(_boutiques())
                    for etat in [_etat_boutique(b)]
                ],
            }
        )


class BoutiqueVue(VuePlateforme):
    @extend_schema(summary="Une boutique", tags=["plateforme"], responses=OpenApiTypes.OBJECT)
    def get(self, request, boutique_id):
        b = get_object_or_404(_boutiques(), pk=boutique_id)
        etat = _etat_boutique(b)
        etat["membres"] = [
            {
                "id": str(m.pk),
                "nom": m.utilisateur.nom_complet,
                "telephone": m.utilisateur.telephone,
                "role": m.role,
                "actif": m.actif,
            }
            for m in b.membres.all()
        ]
        etat["appareils"] = list(
            Appareil.objects.filter(boutique=b)
            .order_by("-derniere_synchro")
            .values("id", "modele", "derniere_synchro", "revoque")
        )
        return Response(etat)


class SuspensionVue(VuePlateforme):
    @extend_schema(
        summary="Suspendre une boutique",
        tags=["plateforme"],
        request=inline_serializer("Suspension", {"motif": serializers.CharField()}),
        responses=OpenApiTypes.OBJECT,
    )
    def post(self, request, boutique_id):
        b = services.suspendre(self.boutique(boutique_id), request.user, request.data.get("motif"))
        return Response({"id": str(b.pk), "statut": b.statut})


class ReactivationVue(VuePlateforme):
    @extend_schema(
        summary="Réactiver une boutique",
        tags=["plateforme"],
        request=None,
        responses=OpenApiTypes.OBJECT,
    )
    def post(self, request, boutique_id):
        b = services.reactiver(self.boutique(boutique_id), request.user)
        return Response({"id": str(b.pk), "statut": b.statut})


class ReinitialisationGerantVue(VuePlateforme):
    @extend_schema(
        summary="Réinitialiser l'accès du gérant",
        tags=["plateforme"],
        request=inline_serializer(
            "Reinitialisation", {"membre_id": serializers.UUIDField(required=False)}
        ),
        responses=inline_serializer(
            "AccesProvisoire",
            {
                "gerant": serializers.CharField(),
                "telephone": serializers.CharField(),
                "mot_de_passe_provisoire": serializers.CharField(),
            },
        ),
    )
    def post(self, request, boutique_id):
        gerant, provisoire = services.reinitialiser_acces_gerant(
            self.boutique(boutique_id), request.user, request.data.get("membre_id")
        )
        reponse = Response(
            {
                "gerant": gerant.utilisateur.nom_complet,
                "telephone": gerant.utilisateur.telephone,
                "mot_de_passe_provisoire": provisoire,
            }
        )
        reponse["Cache-Control"] = "no-store"
        return reponse


class AbonnementSerializer(serializers.Serializer):
    statut = serializers.ChoiceField(choices=Abonnement.Statut.choices, required=False)
    formule = serializers.CharField(max_length=40, required=False, allow_blank=True)
    fin = serializers.DateField(required=False, allow_null=True)
    fin_essai = serializers.DateField(required=False, allow_null=True)
    note = serializers.CharField(max_length=255, required=False, allow_blank=True)


class AbonnementVue(VuePlateforme):
    @extend_schema(
        summary="Modifier l'essai ou l'abonnement",
        tags=["plateforme"],
        request=AbonnementSerializer,
        responses=OpenApiTypes.OBJECT,
    )
    def patch(self, request, boutique_id):
        boutique = self.boutique(boutique_id)
        donnees = AbonnementSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        if not donnees.validated_data:
            raise ErreurMetier("Rien à modifier.", "rien_a_modifier")
        services.modifier_abonnement(boutique, request.user, donnees.validated_data)
        return Response(_etat_boutique(get_object_or_404(_boutiques(), pk=boutique.pk)))


class ComptesEnAttenteVue(VuePlateforme):
    """Activation manuelle des comptes pendant le pilote (décision du sprint 0)."""

    @extend_schema(
        summary="Comptes en attente d'activation",
        tags=["plateforme"],
        responses=OpenApiTypes.OBJECT,
    )
    def get(self, request):
        comptes = Utilisateur.objects.filter(est_verifie=False, is_active=True).order_by("-cree_le")
        return Response(
            [
                {
                    "id": str(u.pk),
                    "nom_complet": u.nom_complet,
                    "telephone": u.telephone,
                    "cree_le": u.cree_le,
                }
                for u in comptes[:200]
            ]
        )


class ActivationCompteVue(VuePlateforme):
    @extend_schema(
        summary="Activer un compte",
        tags=["plateforme"],
        request=None,
        responses=OpenApiTypes.OBJECT,
    )
    def post(self, request, utilisateur_id):
        u = get_object_or_404(Utilisateur, pk=utilisateur_id)
        if u.est_verifie:
            raise ErreurMetier("Ce compte est déjà actif.", "deja_actif", 409)
        u.est_verifie = True
        u.save(update_fields=["est_verifie"])
        return Response({"id": str(u.pk), "est_verifie": True})


class IndicateursVue(VuePlateforme):
    @extend_schema(
        summary="Indicateurs du pilote", tags=["plateforme"], responses=OpenApiTypes.OBJECT
    )
    def get(self, request):
        return Response(usage.indicateurs())


class EvenementsCsvVue(VuePlateforme):
    @extend_schema(
        summary="Événements d'usage anonymisés (CSV)",
        tags=["plateforme"],
        parameters=[OpenApiParameter("du", str), OpenApiParameter("au", str)],
        responses={(200, "text/csv"): OpenApiTypes.BINARY},
    )
    def get(self, request):
        p = request.query_params
        au = lire_jour(p.get("au"), None, "au") if p.get("au") else timezone.now().date()
        du = lire_jour(p.get("du"), None, "du") if p.get("du") else au - timedelta(days=29)
        sortie = io.StringIO()
        ecrivain = csv.writer(sortie, delimiter=";", lineterminator="\r\n")
        ecrivain.writerow(["boutique", "jour", "type", "valeur"])
        ecrivain.writerows(usage.evenements_anonymises(du, au))
        reponse = HttpResponse(
            ("﻿" + sortie.getvalue()).encode(), content_type="text/csv; charset=utf-8"
        )
        reponse["Content-Disposition"] = f'attachment; filename="usage_{du:%Y%m%d}_{au:%Y%m%d}.csv"'
        return reponse


urlpatterns = [
    path("plateforme/boutiques", BoutiquesVue.as_view(), name="plateforme-boutiques"),
    path("plateforme/boutiques/<uuid:boutique_id>", BoutiqueVue.as_view()),
    path("plateforme/boutiques/<uuid:boutique_id>/suspension", SuspensionVue.as_view()),
    path("plateforme/boutiques/<uuid:boutique_id>/reactivation", ReactivationVue.as_view()),
    path(
        "plateforme/boutiques/<uuid:boutique_id>/reinitialisation-gerant",
        ReinitialisationGerantVue.as_view(),
    ),
    path("plateforme/boutiques/<uuid:boutique_id>/abonnement", AbonnementVue.as_view()),
    path("plateforme/comptes-en-attente", ComptesEnAttenteVue.as_view()),
    path("plateforme/comptes/<uuid:utilisateur_id>/activation", ActivationCompteVue.as_view()),
    path("plateforme/indicateurs", IndicateursVue.as_view()),
    path("plateforme/evenements.csv", EvenementsCsvVue.as_view()),
]
