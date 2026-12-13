from rest_framework.routers import SimpleRouter

from . import views

routeur = SimpleRouter(trailing_slash=False)
routeur.register("categories", views.CategorieViewSet, basename="categories")
routeur.register("unites", views.UniteViewSet, basename="unites")
routeur.register("produits", views.ProduitViewSet, basename="produits")

urlpatterns = routeur.urls
