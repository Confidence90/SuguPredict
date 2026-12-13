"""Configuration Django de SuguPredict.

Toutes les valeurs propres à un environnement viennent des variables d'environnement
(voir .env.example). Aucun secret n'est écrit dans ce fichier.
"""

from datetime import timedelta
from pathlib import Path

import environ
from django.core.exceptions import ImproperlyConfigured

BASE_DIR = Path(__file__).resolve().parent.parent

env = environ.Env(
    DJANGO_DEBUG=(bool, False),
    DJANGO_ALLOWED_HOSTS=(list, []),
    SMS_BACKEND=(str, "aucun"),
    SENTRY_DSN=(str, ""),
    SENTRY_ENVIRONMENT=(str, "dev"),
    LOG_LEVEL=(str, "INFO"),
    LOG_JSON=(bool, True),
)
environ.Env.read_env(BASE_DIR / ".env")

DEBUG = env("DJANGO_DEBUG")
# Clé par défaut réservée au développement : `check --deploy` la refuse (préfixe django-insecure).
SECRET_KEY = env(
    "DJANGO_SECRET_KEY", default="django-insecure-dev-seulement-cle-locale-de-developpement"
)
ALLOWED_HOSTS = env("DJANGO_ALLOWED_HOSTS") or (["*"] if DEBUG else [])

INSTALLED_APPS = [
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "rest_framework",
    "rest_framework_simplejwt.token_blacklist",
    "drf_spectacular",
    "commun",
    "comptes",
    "boutiques",
    "audit",
    "catalogue",
    "stock",
    "ventes",
    "sync",
    "tiers",
    "finance",
    "rapports",
    "plateforme",
]

MIDDLEWARE = [
    "commun.middleware.IdentifiantRequeteMiddleware",
    "django.middleware.security.SecurityMiddleware",
    "whitenoise.middleware.WhiteNoiseMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
]

ROOT_URLCONF = "config.urls"
WSGI_APPLICATION = "config.wsgi.application"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        "DIRS": [],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
            ],
        },
    },
]

DATABASES = {
    "default": env.db(
        "DATABASE_URL", default="postgres://sugupredict:sugupredict@localhost:5432/sugupredict"
    )
}
DATABASES["default"]["ATOMIC_REQUESTS"] = True
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

CACHES = {"default": env.cache("CACHE_URL", default="locmemcache://")}

AUTH_USER_MODEL = "comptes.Utilisateur"
PASSWORD_HASHERS = [
    "django.contrib.auth.hashers.Argon2PasswordHasher",
    "django.contrib.auth.hashers.PBKDF2PasswordHasher",
]
AUTH_PASSWORD_VALIDATORS = [
    {
        "NAME": "django.contrib.auth.password_validation.MinimumLengthValidator",
        "OPTIONS": {"min_length": 8},
    },
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "fr"
TIME_ZONE = "Africa/Bamako"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
STATIC_ROOT = BASE_DIR / "staticfiles"
STORAGES = {
    "default": {"BACKEND": "django.core.files.storage.FileSystemStorage"},
    "staticfiles": {"BACKEND": "whitenoise.storage.CompressedManifestStaticFilesStorage"},
}
MEDIA_ROOT = env.path("MEDIA_ROOT", default=BASE_DIR / "media")
MEDIA_URL = "media/"

# --- Sécurité HTTP (production) -------------------------------------------------------
if not DEBUG:
    SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
    SECURE_SSL_REDIRECT = env.bool("DJANGO_SECURE_SSL_REDIRECT", default=True)
    SESSION_COOKIE_SECURE = True
    CSRF_COOKIE_SECURE = True
    SECURE_HSTS_SECONDS = 60 * 60 * 24 * 30
    SECURE_CONTENT_TYPE_NOSNIFF = True

# Le domaine de production n'est pas encore choisi : inclure les sous-domaines ou demander le
# préchargement HSTS sera décidé avec l'hébergement (question ouverte du sprint 0).
SILENCED_SYSTEM_CHECKS = ["security.W005", "security.W021"]

# --- API --------------------------------------------------------------------------------
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": ["boutiques.authentification.JWTMembreAuthentication"],
    "DEFAULT_PERMISSION_CLASSES": ["rest_framework.permissions.IsAuthenticated"],
    "DEFAULT_SCHEMA_CLASS": "drf_spectacular.openapi.AutoSchema",
    "DEFAULT_PAGINATION_CLASS": "commun.pagination.PaginationStandard",
    "EXCEPTION_HANDLER": "commun.erreurs.gestionnaire_exceptions",
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "DEFAULT_THROTTLE_RATES": {
        "connexion": "5/15m",
        "inscription": "5/15m",
        "verification": "10/15m",
    },
}

SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=15),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=30),
    "ROTATE_REFRESH_TOKENS": False,
    "AUTH_HEADER_TYPES": ("Bearer",),
    "SIGNING_KEY": SECRET_KEY,
    "UPDATE_LAST_LOGIN": True,
}

SPECTACULAR_SETTINGS = {
    "TITLE": "API SuguPredict",
    "DESCRIPTION": "Gestion des ventes, des stocks et des dettes pour les petits commerces.",
    "VERSION": "1.0.0",
    "SERVE_INCLUDE_SCHEMA": False,
    "SCHEMA_PATH_PREFIX": r"/api/v1",
    "COMPONENT_SPLIT_REQUEST": True,
}

# --- Métier -------------------------------------------------------------------------------
# "console" : le code de vérification est écrit dans les journaux (développement).
# "aucun"   : pas de SMS ; le compte attend une activation par l'admin plateforme.
SMS_BACKEND = env("SMS_BACKEND")
if SMS_BACKEND == "console" and not DEBUG:
    # Le backend « console » garde les codes en mémoire et les écrit au journal.
    raise ImproperlyConfigured("SMS_BACKEND=console est réservé au développement (DJANGO_DEBUG).")
CODE_VERIFICATION_DUREE = timedelta(minutes=10)
CODE_VERIFICATION_ESSAIS_MAX = 5

# --- Journaux structurés (SP-05) ------------------------------------------------------------
LOG_LEVEL = env("LOG_LEVEL")
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    "filters": {"id_requete": {"()": "commun.journaux.FiltreIdentifiantRequete"}},
    "formatters": {
        "json": {
            "()": "pythonjsonlogger.json.JsonFormatter",
            "fmt": "%(asctime)s %(levelname)s %(name)s %(message)s %(id_requete)s",
            "rename_fields": {"asctime": "horodatage", "levelname": "niveau", "name": "source"},
        },
        "texte": {"format": "%(asctime)s %(levelname)s %(name)s [%(id_requete)s] %(message)s"},
    },
    "handlers": {
        "console": {
            "class": "logging.StreamHandler",
            "filters": ["id_requete"],
            "formatter": "json" if env("LOG_JSON") else "texte",
        }
    },
    "root": {"handlers": ["console"], "level": LOG_LEVEL},
    "loggers": {
        "django.server": {"level": "WARNING"},
        "django.request": {"level": "WARNING"},
    },
}

# --- Suivi des erreurs (SP-05) ----------------------------------------------------------------
if env("SENTRY_DSN"):
    import sentry_sdk

    sentry_sdk.init(
        dsn=env("SENTRY_DSN"),
        environment=env("SENTRY_ENVIRONMENT"),
        send_default_pii=False,
        traces_sample_rate=0.1,
    )
