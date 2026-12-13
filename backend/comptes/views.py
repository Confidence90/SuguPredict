import functools
import logging

from django.contrib.auth.hashers import check_password, make_password
from django.contrib.auth.models import update_last_login
from django.db import transaction
from drf_spectacular.utils import OpenApiResponse, extend_schema
from rest_framework import status
from rest_framework.exceptions import AuthenticationFailed, NotFound
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from boutiques.authentification import charger_membre_actif
from boutiques.jetons import jetons_membre, jetons_utilisateur
from boutiques.models import Boutique, Membre
from boutiques.serializers import BoutiqueSerializer, MembreResumeSerializer
from commun.erreurs import ErreurMetier
from commun.limitation import (
    LimitationConnexion,
    LimitationInscription,
    LimitationVerification,
)
from commun.vues import VuePublique

from . import mfa, sms
from .models import CodeVerification, Utilisateur
from .serializers import (
    AccesSerializer,
    AdhesionSerializer,
    ChangementMotDePasseSerializer,
    ChoixBoutiqueSerializer,
    ConfigurationMfaReponseSerializer,
    ConnexionReponseSerializer,
    ConnexionSerializer,
    InscriptionReponseSerializer,
    InscriptionSerializer,
    JetonsSerializer,
    RafraichissementSerializer,
    UtilisateurSerializer,
    VerificationSerializer,
)

journal = logging.getLogger("sugupredict.comptes")


@functools.cache
def _hash_factice() -> str:
    """Hash factice : la connexion dure le même temps, que le numéro existe ou non."""
    return make_password("mot-de-passe-factice")


def adhesions_actives(utilisateur):
    return (
        Membre.objects.select_related("boutique")
        .filter(utilisateur=utilisateur, actif=True)
        .exclude(boutique__statut=Boutique.Statut.SUSPENDUE)
        .order_by("boutique__nom")
    )


class InscriptionVue(VuePublique, APIView):
    """SP-10 — Le gérant s'inscrit avec son numéro de téléphone."""

    permission_classes = [AllowAny]
    throttle_classes = [LimitationInscription]

    @extend_schema(
        request=InscriptionSerializer,
        responses={201: InscriptionReponseSerializer},
        tags=["auth"],
        summary="Inscription par numéro de téléphone",
    )
    @transaction.atomic
    def post(self, request):
        donnees = InscriptionSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data

        utilisateur = Utilisateur.objects.filter(telephone=d["telephone"]).first()
        if utilisateur and utilisateur.est_verifie:
            raise ErreurMetier(
                "Ce numéro a déjà un compte. Connectez-vous.", code="telephone_deja_utilise"
            )
        if utilisateur is None:
            utilisateur = Utilisateur.objects.create_user(
                d["telephone"], d["mot_de_passe"], nom_complet=d["nom_complet"]
            )
        else:  # inscription reprise avant vérification
            utilisateur.nom_complet = d["nom_complet"]
            utilisateur.set_password(d["mot_de_passe"])
            utilisateur.save(update_fields=["nom_complet", "password"])

        if sms.sms_disponible():
            _, code = CodeVerification.emettre(utilisateur)
            sms.envoyer_code(utilisateur.telephone, code)
            statut_, message = "code_envoye", "Un code à 6 chiffres vous a été envoyé par SMS."
        else:
            statut_ = "en_attente_activation"
            message = "Votre compte sera activé par l'équipe SuguPredict. Vous serez contacté."

        journal.info(
            "inscription",
            extra={"utilisateur_id": str(utilisateur.pk), "statut_inscription": statut_},
        )
        corps = {
            "statut": statut_,
            "message": message,
            "utilisateur": UtilisateurSerializer(utilisateur).data,
        }
        return Response(corps, status=status.HTTP_201_CREATED)


class VerificationVue(VuePublique, APIView):
    """SP-10 — Vérification du numéro par le code reçu."""

    permission_classes = [AllowAny]
    throttle_classes = [LimitationVerification]

    @extend_schema(
        request=VerificationSerializer,
        responses={200: ConnexionReponseSerializer},
        tags=["auth"],
        summary="Vérifier le numéro avec le code SMS",
    )
    @transaction.atomic
    def post(self, request):
        donnees = VerificationSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data

        utilisateur = Utilisateur.objects.filter(
            telephone=d["telephone"], est_verifie=False
        ).first()
        code = (
            CodeVerification.objects.select_for_update()
            .filter(utilisateur=utilisateur, utilise=False)
            .order_by("-cree_le")
            .first()
            if utilisateur
            else None
        )
        if code is None or not code.verifier(d["code"]):
            # Réponse 400 sans exception : la transaction est validée et l'essai reste compté.
            return Response(
                {"code": "code_invalide", "message": "Code incorrect ou expiré.", "champs": {}},
                status=status.HTTP_400_BAD_REQUEST,
            )

        utilisateur.est_verifie = True
        utilisateur.save(update_fields=["est_verifie"])
        return Response(
            {
                "jetons": jetons_utilisateur(utilisateur),
                "utilisateur": UtilisateurSerializer(utilisateur).data,
                "boutiques": [],
            }
        )


class ConnexionVue(VuePublique, APIView):
    """Connexion par téléphone et mot de passe ; renvoie les boutiques de la personne."""

    permission_classes = [AllowAny]
    throttle_classes = [LimitationConnexion]

    @extend_schema(
        request=ConnexionSerializer,
        responses={200: ConnexionReponseSerializer},
        tags=["auth"],
        summary="Connexion",
    )
    def post(self, request):
        donnees = ConnexionSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data

        utilisateur = Utilisateur.objects.filter(telephone=d["telephone"]).first()
        if utilisateur is None:
            check_password(d["mot_de_passe"], _hash_factice())
            raise AuthenticationFailed(
                "Numéro ou mot de passe incorrect.", code="identifiants_invalides"
            )
        if not utilisateur.check_password(d["mot_de_passe"]) or not utilisateur.is_active:
            raise AuthenticationFailed(
                "Numéro ou mot de passe incorrect.", code="identifiants_invalides"
            )
        if not utilisateur.est_verifie:
            raise ErreurMetier(
                "Votre numéro n'est pas encore vérifié.",
                code="compte_non_verifie",
                statut=status.HTTP_403_FORBIDDEN,
            )

        if mfa.mfa_obligatoire(utilisateur):
            if not utilisateur.mfa_secret:
                raise ErreurMetier(
                    "Configurez d'abord la double authentification (POST /auth/mfa/configuration).",
                    code="mfa_a_configurer",
                    statut=status.HTTP_403_FORBIDDEN,
                )
            if not mfa.verifier_code(utilisateur, d.get("code_mfa", "")):
                raise AuthenticationFailed(
                    "Code de double authentification requis ou incorrect.", code="mfa_requis"
                )

        update_last_login(None, utilisateur)
        return Response(
            {
                "jetons": jetons_utilisateur(utilisateur),
                "utilisateur": UtilisateurSerializer(utilisateur).data,
                "boutiques": AdhesionSerializer(adhesions_actives(utilisateur), many=True).data,
            }
        )


class ConfigurationMfaVue(VuePublique, APIView):
    """SP-83 — Première configuration de la double authentification d'un admin plateforme.

    Demande le téléphone et le mot de passe ; renvoie le secret à scanner. Une fois la
    double authentification active (première connexion réussie avec un code), le secret n'est
    plus jamais renvoyé : le perdre passe par une réinitialisation manuelle.
    """

    permission_classes = [AllowAny]
    throttle_classes = [LimitationConnexion]

    @extend_schema(
        request=ConnexionSerializer,
        responses={200: ConfigurationMfaReponseSerializer},
        tags=["auth"],
        summary="Configurer la double authentification (admins)",
    )
    def post(self, request):
        donnees = ConnexionSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        d = donnees.validated_data
        utilisateur = Utilisateur.objects.filter(telephone=d["telephone"]).first()
        if utilisateur is None or not utilisateur.check_password(d["mot_de_passe"]):
            if utilisateur is None:
                check_password(d["mot_de_passe"], _hash_factice())
            raise AuthenticationFailed(
                "Numéro ou mot de passe incorrect.", code="identifiants_invalides"
            )
        if not mfa.mfa_obligatoire(utilisateur):
            raise ErreurMetier(
                "La double authentification concerne les admins plateforme.",
                code="mfa_non_concerne",
            )
        if utilisateur.mfa_active:
            raise ErreurMetier(
                "La double authentification est déjà active.",
                code="mfa_deja_active",
                statut=status.HTTP_409_CONFLICT,
            )
        if not utilisateur.mfa_secret:
            utilisateur.mfa_secret = mfa.generer_secret()
            utilisateur.save(update_fields=["mfa_secret"])
        return Response({"secret": utilisateur.mfa_secret, "uri": mfa.uri_otpauth(utilisateur)})


class ChoixBoutiqueVue(APIView):
    """Choisit la boutique de travail ; renvoie des jetons rattachés à cette boutique."""

    permission_classes = [IsAuthenticated]

    @extend_schema(
        request=ChoixBoutiqueSerializer,
        tags=["auth"],
        responses={200: OpenApiResponse(description="Jetons de boutique, boutique, membre")},
        summary="Choisir la boutique de travail",
    )
    def post(self, request):
        donnees = ChoixBoutiqueSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        membre = (
            adhesions_actives(request.user)
            .filter(boutique_id=donnees.validated_data["boutique_id"])
            .first()
        )
        if membre is None:
            raise NotFound("Vous n'êtes pas membre de cette boutique.")
        return Response(
            {
                "jetons": jetons_membre(membre),
                "boutique": BoutiqueSerializer(membre.boutique).data,
                "membre": MembreResumeSerializer(membre).data,
            }
        )


class RafraichissementVue(VuePublique, APIView):
    """Nouveau jeton d'accès. Refusé si le membre a été désactivé entre-temps (SP-15)."""

    permission_classes = [AllowAny]

    @extend_schema(
        request=RafraichissementSerializer,
        responses={200: AccesSerializer},
        tags=["auth"],
        summary="Renouveler le jeton d'accès",
    )
    def post(self, request):
        donnees = RafraichissementSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        try:
            jeton = RefreshToken(donnees.validated_data["rafraichissement"])
        except TokenError as exc:
            raise AuthenticationFailed(
                "Session expirée. Reconnectez-vous.", code="jeton_invalide"
            ) from exc

        utilisateur = Utilisateur.objects.filter(pk=jeton.get("user_id"), is_active=True).first()
        if utilisateur is None:
            raise AuthenticationFailed("Session expirée. Reconnectez-vous.", code="jeton_invalide")
        if jeton.get("membre_id"):
            charger_membre_actif(utilisateur.pk, jeton["membre_id"])
        return Response({"acces": str(jeton.access_token)})


class DeconnexionVue(APIView):
    """Révoque le jeton de rafraîchissement : la session ne peut plus être prolongée."""

    permission_classes = [IsAuthenticated]

    @extend_schema(
        request=RafraichissementSerializer,
        responses={204: None},
        tags=["auth"],
        summary="Déconnexion",
    )
    def post(self, request):
        donnees = RafraichissementSerializer(data=request.data)
        donnees.is_valid(raise_exception=True)
        try:
            jeton = RefreshToken(donnees.validated_data["rafraichissement"])
        except TokenError:
            return Response(status=status.HTTP_204_NO_CONTENT)
        if str(jeton.get("user_id")) == str(request.user.pk):
            jeton.blacklist()
        return Response(status=status.HTTP_204_NO_CONTENT)


class ChangementMotDePasseVue(APIView):
    """Remplace le mot de passe (obligatoire après un mot de passe provisoire du gérant)."""

    permission_classes = [IsAuthenticated]

    @extend_schema(
        request=ChangementMotDePasseSerializer,
        responses={200: JetonsSerializer},
        tags=["auth"],
        summary="Changer de mot de passe",
    )
    def post(self, request):
        donnees = ChangementMotDePasseSerializer(data=request.data, context={"request": request})
        donnees.is_valid(raise_exception=True)
        utilisateur = request.user
        if not utilisateur.check_password(donnees.validated_data["ancien_mot_de_passe"]):
            raise ErreurMetier("Mot de passe actuel incorrect.", code="mot_de_passe_incorrect")
        utilisateur.set_password(donnees.validated_data["nouveau_mot_de_passe"])
        utilisateur.doit_changer_mot_de_passe = False
        utilisateur.save(update_fields=["password", "doit_changer_mot_de_passe"])
        membre = getattr(utilisateur, "membre", None)
        return Response(jetons_membre(membre) if membre else jetons_utilisateur(utilisateur))
