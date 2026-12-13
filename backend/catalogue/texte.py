import unicodedata


def normaliser_recherche(texte: str) -> str:
    """Minuscules, sans accents ni espaces superflus : « Lait Nido 400g » → « lait nido 400g »."""
    decompose = unicodedata.normalize("NFKD", texte or "")
    sans_accents = "".join(c for c in decompose if not unicodedata.combining(c))
    return " ".join(sans_accents.lower().split())
