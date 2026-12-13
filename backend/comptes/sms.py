"""Envoi des codes de vérification.

Aucun fournisseur SMS n'est contracté pour l'instant (question ouverte du sprint 0).
- "console" : le code est écrit dans les journaux, pour le développement.
- "aucun"   : aucun envoi ; le compte attend une activation par l'admin plateforme.
Un fournisseur réel s'ajoutera ici sous un nouveau nom de backend.
"""

import logging

from django.conf import settings

journal = logging.getLogger("sugupredict.sms")


def sms_disponible() -> bool:
    return settings.SMS_BACKEND != "aucun"


def envoyer_code(telephone: str, code: str) -> None:
    backend = settings.SMS_BACKEND
    if backend == "console":
        # Développement uniquement : jamais en production.
        journal.warning("Code de vérification pour %s : %s", telephone, code)
        return
    if backend == "aucun":
        return
    raise RuntimeError(f"Backend SMS inconnu : {backend}")


def envoyer_message(telephone: str, texte: str) -> bool:
    """Message libre (rappel de fin d'essai…). Renvoie False si aucun envoi n'est possible."""
    backend = settings.SMS_BACKEND
    if backend == "console":
        journal.warning("SMS pour %s : %s", telephone, texte)
        return True
    if backend == "aucun":
        return False
    raise RuntimeError(f"Backend SMS inconnu : {backend}")
