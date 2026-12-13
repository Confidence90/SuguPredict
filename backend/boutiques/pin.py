"""Empreinte du code PIN, au format pbkdf2_sha256 de Django avec moins d'itérations.

Le téléphone calcule la même empreinte (mobile/lib/core/pin.dart) : il peut ainsi vérifier sans
réseau le PIN d'un gérant qui autorise une remise (SP-31). Un PIN de 4 chiffres reste devinable
par qui a accès aux fichiers du téléphone : c'est une barrière de comptoir, pas un secret fort.
Chaque remise autorisée est donc inscrite à l'audit avec le nom du gérant.
"""

from django.contrib.auth.hashers import PBKDF2PasswordHasher


class HacheurPin(PBKDF2PasswordHasher):
    iterations = 20_000


def empreinte_pin(pin: str) -> str:
    hacheur = HacheurPin()
    return hacheur.encode(pin, hacheur.salt())


def verifier_pin(pin: str, empreinte: str) -> bool:
    return bool(empreinte) and HacheurPin().verify(pin, empreinte)
