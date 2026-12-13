"""Jetons JWT. Deux niveaux :

- jeton utilisateur : identifie la personne (avant le choix d'une boutique) ;
- jeton de boutique : porte aussi `boutique_id`, `membre_id` et `role`.

La boutique courante vient toujours du jeton, jamais de l'URL ni du corps (ADR-005).
"""

from rest_framework_simplejwt.tokens import RefreshToken


def jetons_utilisateur(utilisateur) -> dict:
    rafraichissement = RefreshToken.for_user(utilisateur)
    return {"acces": str(rafraichissement.access_token), "rafraichissement": str(rafraichissement)}


def jetons_membre(membre) -> dict:
    rafraichissement = RefreshToken.for_user(membre.utilisateur)
    rafraichissement["boutique_id"] = str(membre.boutique_id)
    rafraichissement["membre_id"] = str(membre.id)
    rafraichissement["role"] = membre.role
    return {"acces": str(rafraichissement.access_token), "rafraichissement": str(rafraichissement)}
