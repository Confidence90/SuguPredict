"""Envoi des codes de vérification.

Aucun fournisseur SMS n'est contracté pour l'instant (question ouverte du sprint 0).
- "console" : développement seulement (refusé si DJANGO_DEBUG est faux). Le message est gardé
  dans `boite_envoi` ; le journal affiche le code ou le texte, jamais le numéro.
- "aucun"   : aucun envoi ; le compte attend une activation par l'admin plateforme.
Un fournisseur réel s'ajoutera ici sous un nouveau nom de backend.
"""

import logging
from collections import deque

from django.conf import settings

journal = logging.getLogger("sugupredict.sms")

# Derniers messages du backend « console » : (destinataire, texte). Mémoire du processus.
boite_envoi: deque[tuple[str, str]] = deque(maxlen=100)


def sms_disponible() -> bool:
    return settings.SMS_BACKEND != "aucun"


def _console(telephone: str, texte: str) -> None:
    boite_envoi.append((telephone, texte))


def envoyer_code(telephone: str, code: str) -> None:
    backend = settings.SMS_BACKEND
    if backend == "console":
        _console(telephone, f"Code SuguPredict : {code}")
        journal.warning("Code de vérification (développement) : %s", code)
        return
    if backend == "aucun":
        return
    raise RuntimeError(f"Backend SMS inconnu : {backend}")


def envoyer_message(telephone: str, texte: str) -> bool:
    """Message libre (rappel de fin d'essai…). Renvoie False si aucun envoi n'est possible."""
    backend = settings.SMS_BACKEND
    if backend == "console":
        _console(telephone, texte)
        journal.warning("SMS (développement) : %s", texte)
        return True
    if backend == "aucun":
        return False
    raise RuntimeError(f"Backend SMS inconnu : {backend}")
