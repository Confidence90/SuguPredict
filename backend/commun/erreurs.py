"""Format d'erreur unique de l'API : {"code", "message", "champs"}.

Voir docs/conception/05-api.md.
"""

from django.core.exceptions import PermissionDenied as DjangoPermissionDenied
from django.http import Http404
from rest_framework import exceptions, status
from rest_framework.views import exception_handler


class ErreurMetier(exceptions.APIException):
    """Erreur métier avec un code stable que les clients peuvent tester."""

    status_code = status.HTTP_400_BAD_REQUEST
    default_code = "erreur_metier"
    default_detail = "Opération impossible."

    def __init__(self, message=None, code=None, statut=None):
        if statut is not None:
            self.status_code = statut
        super().__init__(message or self.default_detail, code or self.default_code)


_CODES = {
    exceptions.NotAuthenticated: "non_authentifie",
    exceptions.AuthenticationFailed: "authentification_echouee",
    exceptions.PermissionDenied: "permission_refusee",
    exceptions.NotFound: "introuvable",
    exceptions.MethodNotAllowed: "methode_non_autorisee",
    exceptions.Throttled: "trop_de_tentatives",
    exceptions.ParseError: "requete_illisible",
}


def gestionnaire_exceptions(exc, context):
    if isinstance(exc, Http404):
        exc = exceptions.NotFound()
    elif isinstance(exc, DjangoPermissionDenied):
        exc = exceptions.PermissionDenied()
    response = exception_handler(exc, context)
    if response is None:
        return None

    if isinstance(exc, exceptions.ValidationError):
        corps = {
            "code": "donnees_invalides",
            "message": "Certaines données sont invalides.",
            "champs": response.data
            if isinstance(response.data, dict)
            else {"non_champ": response.data},
        }
    else:
        detail = getattr(exc, "detail", None)
        code = getattr(detail, "code", None)
        # Un code précis (ex. "membre_inactif") est gardé ; le code DRF par défaut est traduit.
        if code is None or code == getattr(exc, "default_code", None):
            code = next((c for t, c in _CODES.items() if isinstance(exc, t)), code or "erreur")
        corps = {"code": code, "message": str(detail) if detail else "Erreur.", "champs": {}}

    response.data = corps
    return response
