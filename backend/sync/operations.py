"""Opérations acceptées par /sync/push : type → fonction(membre, payload, contexte) → résultat."""

from stock.receptions import enregistrer_reception
from tiers.serializers import ClientSerializer, FournisseurSerializer
from tiers.services import enregistrer_referentiel
from ventes.services import annuler_vente, enregistrer_vente


def _vente_enregistrer(membre, payload, *, occurred_at, appareil_id):
    vente = enregistrer_vente(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"vente_id": str(vente.pk), "numero": vente.numero, "total_net": vente.total_net}


def _vente_annuler(membre, payload, *, occurred_at, appareil_id):
    vente, annulee = annuler_vente(
        membre, payload, occurred_at=occurred_at, appareil_id=appareil_id
    )
    return {"vente_id": str(vente.pk), "deja_annulee": not annulee}


def _reception_enregistrer(membre, payload, *, occurred_at, appareil_id):
    reception = enregistrer_reception(
        membre, payload, occurred_at=occurred_at, appareil_id=appareil_id
    )
    return {"reception_id": str(reception.pk), "total": reception.total}


def _referentiel(classe, entite, droit):
    def traiter(membre, payload, *, occurred_at, appareil_id):
        objet = enregistrer_referentiel(membre, classe, entite, droit, payload)
        return {"id": str(objet.pk), "version": objet.version}

    return traiter


OPERATIONS = {
    "vente.enregistrer": _vente_enregistrer,
    "vente.annuler": _vente_annuler,
    "reception.enregistrer": _reception_enregistrer,
    "client.enregistrer": _referentiel(ClientSerializer, "client", "ventes.credit"),
    "fournisseur.enregistrer": _referentiel(
        FournisseurSerializer, "fournisseur", "fournisseurs.gerer"
    ),
}
