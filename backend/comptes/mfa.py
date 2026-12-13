"""SP-83 — Double authentification des admins plateforme : code TOTP à 6 chiffres
(RFC 6238, HMAC-SHA1, pas de 30 s), compatible Google Authenticator, Aegis, FreeOTP.

Écrit avec la bibliothèque standard : pas de dépendance de plus pour 40 lignes.
"""

import base64
import hashlib
import hmac
import secrets
import struct
import time
from urllib.parse import quote

PAS = 30
CHIFFRES = 6
TOLERANCE = 1  # un pas avant ou après : horloge du téléphone un peu décalée


def mfa_obligatoire(utilisateur) -> bool:
    return bool(utilisateur.est_admin_plateforme or utilisateur.is_staff)


def generer_secret() -> str:
    return base64.b32encode(secrets.token_bytes(20)).decode()


def code_totp(secret: str, pas: int) -> str:
    cle = base64.b32decode(secret, casefold=True)
    empreinte = hmac.new(cle, struct.pack(">Q", pas), hashlib.sha1).digest()
    decalage = empreinte[-1] & 0x0F
    valeur = struct.unpack(">I", empreinte[decalage : decalage + 4])[0] & 0x7FFFFFFF
    return f"{valeur % 10**CHIFFRES:0{CHIFFRES}d}"


def pas_courant(instant: float | None = None) -> int:
    return int((time.time() if instant is None else instant) // PAS)


def uri_otpauth(utilisateur) -> str:
    compte = quote(f"SuguPredict:{utilisateur.telephone}")
    return f"otpauth://totp/{compte}?secret={utilisateur.mfa_secret}&issuer=SuguPredict"


def verifier_code(utilisateur, code: str, instant: float | None = None) -> bool:
    """Vrai si le code est bon. Un code déjà utilisé est refusé (rejeu), et la première
    vérification réussie active la double authentification."""
    code = (code or "").strip().replace(" ", "")
    if not utilisateur.mfa_secret or len(code) != CHIFFRES or not code.isdigit():
        return False
    courant = pas_courant(instant)
    for pas in range(courant - TOLERANCE, courant + TOLERANCE + 1):
        if pas <= utilisateur.mfa_dernier_pas:
            continue
        if hmac.compare_digest(code_totp(utilisateur.mfa_secret, pas), code):
            utilisateur.mfa_dernier_pas = pas
            utilisateur.mfa_active = True
            utilisateur.save(update_fields=["mfa_dernier_pas", "mfa_active"])
            return True
    return False
