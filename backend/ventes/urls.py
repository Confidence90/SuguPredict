from rest_framework.routers import SimpleRouter

from .views import VenteViewSet

routeur = SimpleRouter(trailing_slash=False)
routeur.register("ventes", VenteViewSet, basename="ventes")

urlpatterns = routeur.urls
