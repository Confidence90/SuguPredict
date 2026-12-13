import logging
import re
import time
import uuid

from .journaux import id_requete_courante

journal = logging.getLogger("sugupredict.requetes")
_ID_VALIDE = re.compile(r"^[A-Za-z0-9-]{8,64}$")


class IdentifiantRequeteMiddleware:
    """Attribue un identifiant à chaque requête et journalise méthode, chemin, statut, durée.

    Le corps des requêtes n'est jamais journalisé (mots de passe, données de vente).
    """

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        recu = request.headers.get("X-Request-ID", "")
        id_requete = recu if _ID_VALIDE.match(recu) else uuid.uuid4().hex
        jeton = id_requete_courante.set(id_requete)
        debut = time.monotonic()
        try:
            response = self.get_response(request)
            response["X-Request-ID"] = id_requete
            journal.info(
                "requete",
                extra={
                    "methode": request.method,
                    "chemin": request.path,
                    "statut": response.status_code,
                    "duree_ms": round((time.monotonic() - debut) * 1000),
                },
            )
            return response
        finally:
            id_requete_courante.reset(jeton)
