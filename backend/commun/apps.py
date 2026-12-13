from django.apps import AppConfig


class CommunConfig(AppConfig):
    name = "commun"

    def ready(self):
        from . import schema  # noqa: F401  (enregistre l'extension OpenAPI d'authentification)
