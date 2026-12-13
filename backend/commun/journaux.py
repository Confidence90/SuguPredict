"""Journaux structurés : chaque ligne porte l'identifiant de la requête en cours."""

import contextvars
import logging

id_requete_courante: contextvars.ContextVar[str] = contextvars.ContextVar("id_requete", default="-")


class FiltreIdentifiantRequete(logging.Filter):
    def filter(self, record: logging.LogRecord) -> bool:
        record.id_requete = id_requete_courante.get()
        return True
