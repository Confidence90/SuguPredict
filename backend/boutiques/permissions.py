"""Matrice des droits par rôle (docs/conception/03-roles-et-permissions.md).

Source unique côté serveur ; renvoyée telle quelle à l'application par GET /moi pour masquer
les actions interdites.
"""

from rest_framework.permissions import BasePermission

from .models import Role

G, C, M, K = Role.GERANT, Role.CAISSIER, Role.MAGASINIER, Role.COMPTABLE

PERMISSIONS_PAR_ACTION: dict[str, set[str]] = {
    "boutique.modifier": {G},
    "membres.gerer": {G},
    "catalogue.consulter": {G, C, M, K},
    "catalogue.modifier": {G},
    "prix.modifier": {G},
    "ventes.enregistrer": {G, C},
    "ventes.remise": {G, C},
    "ventes.remise_hors_plafond": {G},  # le caissier y accède avec le PIN du gérant
    "ventes.credit": {G, C},
    "ventes.annuler": {G},
    "remboursements.enregistrer": {G, C},
    "receptions.enregistrer": {G, M},
    "stock.ajuster": {G, M},
    "inventaires.compter": {G, M},
    "inventaires.valider": {G},
    "fournisseurs.gerer": {G, M},
    "depenses.enregistrer": {G},
    "caisse.cloturer": {G, C},
    "rapports.consulter": {G, K},
    "exports.generer": {G, K},
    "audit.consulter": {G, K},
}


def permissions_du_role(role: str) -> list[str]:
    return sorted(action for action, roles in PERMISSIONS_PAR_ACTION.items() if role in roles)


def role_autorise(role: str, action: str) -> bool:
    if action not in PERMISSIONS_PAR_ACTION:
        raise KeyError(f"Action inconnue : {action}")
    return role in PERMISSIONS_PAR_ACTION[action]


def membre_courant(request):
    return getattr(request.user, "membre", None)


class EstMembre(BasePermission):
    """Le jeton est rattaché à une boutique et le membre est actif."""

    message = "Choisissez d'abord une boutique."

    def has_permission(self, request, view):
        return membre_courant(request) is not None


def APermission(action: str):  # noqa: N802 (s'utilise comme une classe)
    """Fabrique une permission DRF : `permission_classes = [APermission("ventes.annuler")]`."""
    if action not in PERMISSIONS_PAR_ACTION:
        raise KeyError(f"Action inconnue : {action}")

    class _Permission(BasePermission):
        message = "Votre rôle ne permet pas cette action."

        def has_permission(self, request, view):
            membre = membre_courant(request)
            return membre is not None and role_autorise(membre.role, action)

    _Permission.__name__ = f"APermission[{action}]"
    return _Permission
