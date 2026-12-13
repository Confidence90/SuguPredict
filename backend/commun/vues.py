"""Briques de vues partagées."""


class VueBoutiqueMixin:
    """Restreint toute vue générique à la boutique du jeton (ADR-005, SP-04).

    - lecture : seuls les objets de la boutique courante sont visibles ; ceux d'une autre
      boutique renvoient 404, comme s'ils n'existaient pas ;
    - création : la boutique est imposée par le serveur, jamais lue dans le corps.
    """

    def boutique_courante(self):
        return self.request.user.membre.boutique

    def get_queryset(self):
        return super().get_queryset().filter(boutique=self.boutique_courante())

    def perform_create(self, serializer):
        serializer.save(boutique=self.boutique_courante())


class VuePublique:
    """Vue sans authentification (inscription, connexion…).

    Déclare quand même le schéma Bearer : DRF renvoie alors 401, et non 403, sur un échec
    d'authentification.
    """

    authentication_classes = []

    def get_authenticate_header(self, request):
        return 'Bearer realm="api"'
