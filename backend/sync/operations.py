"""Opérations acceptées par /sync/push : type → fonction(membre, payload, contexte) → résultat."""

from ventes.services import enregistrer_vente


def _vente_enregistrer(membre, payload, *, occurred_at, appareil_id):
    vente = enregistrer_vente(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"vente_id": str(vente.pk), "numero": vente.numero, "total_net": vente.total_net}


OPERATIONS = {
    "vente.enregistrer": _vente_enregistrer,
}
