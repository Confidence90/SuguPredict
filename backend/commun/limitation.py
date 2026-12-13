from rest_framework.throttling import SimpleRateThrottle

_UNITES = {"s": 1, "m": 60, "h": 3600, "d": 86400}


class LimitationParTelephone(SimpleRateThrottle):
    """Limite les essais par numéro de téléphone et par adresse IP (SP-82).

    Accepte un débit de la forme "5/15m" en plus de la syntaxe DRF habituelle.
    """

    def parse_rate(self, rate):
        if rate is None:
            return (None, None)
        nombre, periode = rate.split("/")
        multiple = int(periode[:-1] or 1)
        return int(nombre), multiple * _UNITES[periode[-1]]

    def get_cache_key(self, request, view):
        telephone = str(request.data.get("telephone", "")).replace(" ", "")
        return self.cache_format % {
            "scope": self.scope,
            "ident": f"{telephone}:{self.get_ident(request)}",
        }


class LimitationConnexion(LimitationParTelephone):
    scope = "connexion"


class LimitationInscription(LimitationParTelephone):
    scope = "inscription"


class LimitationVerification(LimitationParTelephone):
    scope = "verification"
