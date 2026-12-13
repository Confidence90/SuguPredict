from drf_spectacular.contrib.rest_framework_simplejwt import SimpleJWTScheme


class SchemaJWTMembre(SimpleJWTScheme):
    target_class = "boutiques.authentification.JWTMembreAuthentication"
    name = "jwtMembre"
