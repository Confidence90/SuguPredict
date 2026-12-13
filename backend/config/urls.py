from django.contrib import admin
from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView, SpectacularSwaggerView

from commun.views import sante

api_v1 = [
    path("sante", sante, name="sante"),
    path("auth/", include("comptes.urls")),
    path("", include("boutiques.urls")),
    path("", include("catalogue.urls")),
    path("", include("sync.urls")),
    path("", include("tiers.urls")),
    path("", include("ventes.urls")),
    path("", include("stock.views")),
    path("", include("finance.views")),
    path("", include("rapports.views")),
    path("", include("audit.views")),
    path("", include("plateforme.views")),
    path("schema/", SpectacularAPIView.as_view(), name="schema"),
    path("docs/", SpectacularSwaggerView.as_view(url_name="schema"), name="docs"),
]

urlpatterns = [
    path("admin/", admin.site.urls),
    path("api/v1/", include(api_v1)),
]
