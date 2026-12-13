from django.urls import path
from rest_framework.routers import SimpleRouter

from . import views

routeur = SimpleRouter(trailing_slash=False)
routeur.register("categories", views.CategorieViewSet, basename="categories")
routeur.register("unites", views.UniteViewSet, basename="unites")
routeur.register("produits", views.ProduitViewSet, basename="produits")

# Avant le routeur : « produits/import » ne doit pas être lu comme un identifiant de produit.
urlpatterns = [
    path("produits/import", views.ImportVue.as_view(), name="produits-import"),
    path("produits/import/modele.csv", views.ModeleImportVue.as_view(), name="produits-modele"),
    *routeur.urls,
]
