from rest_framework.exceptions import AuthenticationFailed
from rest_framework_simplejwt.authentication import JWTAuthentication

from .models import Boutique, Membre


def charger_membre_actif(utilisateur_id, membre_id) -> Membre:
    """Renvoie le membre du jeton s'il est toujours actif ; lève AuthenticationFailed sinon."""
    membre = (
        Membre.objects.select_related("boutique", "utilisateur")
        .filter(pk=membre_id, utilisateur_id=utilisateur_id)
        .first()
    )
    if membre is None or not membre.actif:
        raise AuthenticationFailed(
            "Votre accès à cette boutique a été retiré.", code="membre_inactif"
        )
    if membre.boutique.statut == Boutique.Statut.SUSPENDUE:
        raise AuthenticationFailed("Cette boutique est suspendue.", code="boutique_suspendue")
    return membre


class JWTMembreAuthentication(JWTAuthentication):
    """Authentification JWT qui attache `request.user.membre` quand le jeton vise une boutique.

    Le membre est relu à chaque requête : une désactivation (SP-15) ou une suspension de la
    boutique prend effet immédiatement, sans attendre l'expiration du jeton.
    """

    def authenticate(self, request):
        resultat = super().authenticate(request)
        if resultat is None:
            return None
        utilisateur, jeton = resultat
        utilisateur.membre = None
        membre_id = jeton.get("membre_id")
        if membre_id:
            utilisateur.membre = charger_membre_actif(utilisateur.pk, membre_id)
        return utilisateur, jeton
