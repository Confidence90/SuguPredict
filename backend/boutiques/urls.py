from django.urls import path
from rest_framework.routers import SimpleRouter

from . import views

routeur = SimpleRouter(trailing_slash=False)
routeur.register("membres", views.MembreViewSet, basename="membres")

urlpatterns = [
    path("boutiques", views.CreationBoutiqueVue.as_view(), name="creation-boutique"),
    path("boutique", views.BoutiqueCouranteVue.as_view(), name="boutique-courante"),
    path("moi", views.MoiVue.as_view(), name="moi"),
    path("moi/pin", views.PinVue.as_view(), name="moi-pin"),
    path("appareils", views.AppareilVue.as_view(), name="appareils"),
    *routeur.urls,
]
