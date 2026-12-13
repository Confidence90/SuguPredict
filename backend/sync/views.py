import json

from django.db import IntegrityError, transaction
from django.db.models import Max
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import exceptions, generics, serializers, status
from rest_framework.response import Response
from rest_framework.views import APIView

from boutiques.permissions import APermission, EstMembre
from commun.erreurs import ErreurMetier
from comptes.models import Appareil
from plateforme import usage

from .models import Changement, OperationRecue
from .operations import OPERATIONS
from .pull import changements_depuis
from .serializers import (
    PullParametresSerializer,
    PullReponseSerializer,
    PushReponseSerializer,
    PushSerializer,
)


def _seq_serveur(boutique):
    return Changement.objects.filter(boutique=boutique).aggregate(m=Max("seq"))["m"] or 0


def _en_json(valeur):
    return json.loads(json.dumps(valeur, default=str))


def appareil_de_la_boutique(appareil_id, membre):
    appareil = Appareil.objects.filter(pk=appareil_id).first()
    if appareil is None or appareil.boutique_id != membre.boutique_id:
        raise ErreurMetier(
            "Appareil inconnu : enregistrez-le d'abord.",
            "appareil_inconnu",
            status.HTTP_409_CONFLICT,
        )
    if appareil.revoque:
        raise ErreurMetier(
            "Cet appareil a été révoqué.", "appareil_revoque", status.HTTP_403_FORBIDDEN
        )
    return appareil


class PushVue(APIView):
    """SP-61, SP-62 — Reçoit les opérations d'un téléphone, une transaction par opération.

    Une opération déjà reçue (même `op_id`) revient en `doublon` sans rien refaire.
    """

    permission_classes = [EstMembre]

    @extend_schema(
        request=PushSerializer,
        responses=PushReponseSerializer,
        tags=["synchronisation"],
        summary="Envoyer des opérations",
    )
    def post(self, request):
        donnees = PushSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data
        membre = request.user.membre

        # Le téléphone n'envoie que les opérations de la personne connectée ; celles d'un autre
        # employé attendent sa prochaine connexion. Rien n'est enregistré si le lot est mélangé.
        if any(op["membre_id"] != membre.pk for op in d["operations"]):
            raise exceptions.ValidationError(
                {"operations": "Toutes les opérations doivent venir du membre connecté."}
            )

        appareil = appareil_de_la_boutique(d["appareil_id"], membre)
        resultats = [self._appliquer(op, membre, appareil) for op in d["operations"]]

        maintenant = timezone.now()
        appliquees = [
            op
            for op, r in zip(d["operations"], resultats, strict=True)
            if r["statut"] == "appliquee"
        ]
        usage.noter(
            membre.boutique,
            synchro=1,
            operations=len(appliquees),
            ventes=sum(op["type"] == "vente.enregistrer" for op in appliquees),
            rejets=sum(r["statut"] == "rejetee" for r in resultats),
        )
        Appareil.objects.filter(pk=appareil.pk).update(derniere_synchro=maintenant, membre=membre)
        return Response(
            {
                "resultats": resultats,
                "seq_serveur": _seq_serveur(membre.boutique),
                "heure_serveur": maintenant,
            }
        )

    def _appliquer(self, op, membre, appareil):
        op_id = op["op_id"]
        try:
            with transaction.atomic():
                trace = OperationRecue.objects.create(
                    op_id=op_id,
                    boutique=membre.boutique,
                    appareil=appareil,
                    membre=membre,
                    type=op["type"],
                    statut=OperationRecue.Statut.APPLIQUEE,
                    payload=_en_json(op["payload"]),
                    occurred_at=op["occurred_at"],
                )
        except IntegrityError:
            initiale = OperationRecue.objects.filter(pk=op_id).first()
            if initiale is None or initiale.boutique_id != membre.boutique_id:
                return {"op_id": op_id, "statut": "rejetee", "motif": "donnees_invalides"}
            return {
                "op_id": op_id,
                "statut": "doublon",
                "statut_initial": initiale.statut,
                "resultat": initiale.resultat,
            }

        traitement = OPERATIONS.get(op["type"])
        try:
            if traitement is None:
                raise exceptions.ValidationError({"type": f"Opération inconnue : {op['type']}"})
            with transaction.atomic():
                resultat = traitement(
                    membre, op["payload"], occurred_at=op["occurred_at"], appareil_id=appareil.pk
                )
        except exceptions.ValidationError as exc:
            motif, detail = "donnees_invalides", _en_json(exc.detail)
        except exceptions.APIException as exc:
            motif = getattr(exc.detail, "code", None) or exc.default_code
            detail = str(exc.detail)
        except IntegrityError as exc:
            motif, detail = "donnees_invalides", str(exc).splitlines()[0]
        else:
            trace.resultat = _en_json(resultat)
            trace.save(update_fields=["resultat"])
            return {"op_id": op_id, "statut": "appliquee", "resultat": trace.resultat}

        trace.statut = OperationRecue.Statut.REJETEE
        trace.motif = motif
        trace.detail = detail
        trace.save(update_fields=["statut", "motif", "detail"])
        return {"op_id": op_id, "statut": "rejetee", "motif": motif, "detail": detail}


class PullVue(APIView):
    """SP-60, SP-62 — État à jour des entités modifiées depuis `depuis` (0 = tout)."""

    permission_classes = [EstMembre]

    @extend_schema(
        parameters=[PullParametresSerializer],
        responses=PullReponseSerializer,
        tags=["synchronisation"],
        summary="Recevoir les changements",
    )
    def get(self, request):
        p = PullParametresSerializer(data=request.query_params)
        p.is_valid(raise_exception=True)
        changements, seq_max, encore = changements_depuis(
            request.user.membre.boutique, p.validated_data["depuis"], p.validated_data["limite"]
        )
        return Response(
            {
                "changements": changements,
                "seq_max": seq_max,
                "encore": encore,
                "heure_serveur": timezone.now(),
            }
        )


class RejetSerializer(serializers.ModelSerializer):
    auteur = serializers.CharField(source="membre.utilisateur.nom_complet", read_only=True)

    class Meta:
        model = OperationRecue
        fields = [
            "op_id",
            "type",
            "motif",
            "detail",
            "payload",
            "auteur",
            "membre",
            "appareil",
            "occurred_at",
            "received_at",
        ]
        read_only_fields = fields


@extend_schema(summary="Opérations refusées à vérifier", tags=["sync"])
class RejetsVue(generics.ListAPIView):
    """SP-64 — Opérations refusées par le serveur, les plus récentes d'abord. Aucune ne disparaît
    en silence : le gérant voit le motif, l'auteur et le contenu envoyé."""

    serializer_class = RejetSerializer
    permission_classes = [APermission("audit.consulter")]

    def get_queryset(self):
        return (
            OperationRecue.objects.filter(
                boutique=self.request.user.membre.boutique,
                statut=OperationRecue.Statut.REJETEE,
            )
            .select_related("membre__utilisateur")
            .order_by("-received_at")
        )
