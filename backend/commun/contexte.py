"""Contexte de sérialiseur pour un membre hors requête HTTP (opérations rejouées par /sync/push)."""

from types import SimpleNamespace


def contexte_membre(membre):
    return {"request": SimpleNamespace(user=SimpleNamespace(membre=membre))}
