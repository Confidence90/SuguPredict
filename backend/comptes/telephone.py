"""Normalisation des numéros de téléphone au format E.164 (+223XXXXXXXX)."""

import re

from django.core.exceptions import ValidationError

INDICATIF_MALI = "+223"
_E164 = re.compile(r"^\+[1-9]\d{7,14}$")


def normaliser_telephone(valeur: str) -> str:
    """Accepte « 76 12 34 56 », « 0022376123456 » ou « +223 76 12 34 56 »."""
    brut = re.sub(r"[\s.\-()]", "", str(valeur or ""))
    if brut.startswith("00"):
        brut = "+" + brut[2:]
    if re.fullmatch(r"\d{8}", brut):
        brut = INDICATIF_MALI + brut
    if not _E164.fullmatch(brut):
        raise ValidationError("Numéro de téléphone invalide.", code="telephone_invalide")
    return brut
