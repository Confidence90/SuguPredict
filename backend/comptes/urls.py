from django.urls import path

from . import views

urlpatterns = [
    path("inscription", views.InscriptionVue.as_view(), name="inscription"),
    path("verification", views.VerificationVue.as_view(), name="verification"),
    path("connexion", views.ConnexionVue.as_view(), name="connexion"),
    path("mfa/configuration", views.ConfigurationMfaVue.as_view(), name="mfa-configuration"),
    path("boutique", views.ChoixBoutiqueVue.as_view(), name="choix-boutique"),
    path("rafraichir", views.RafraichissementVue.as_view(), name="rafraichir"),
    path("deconnexion", views.DeconnexionVue.as_view(), name="deconnexion"),
    path("mot-de-passe", views.ChangementMotDePasseVue.as_view(), name="mot-de-passe"),
]
