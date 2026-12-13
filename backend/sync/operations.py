"""Opérations acceptées par /sync/push : type → fonction(membre, payload, contexte) → résultat."""

from catalogue.serializers import CategorieSerializer, UniteSerializer
from catalogue.services import enregistrer_produit
from finance.caisse import cloturer_caisse
from finance.services import enregistrer_depense, enregistrer_remboursement
from stock.ajustements import ajuster_stock, compter_inventaire, valider_inventaire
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


def _stock_ajuster(membre, payload, *, occurred_at, appareil_id):
    mouvement = ajuster_stock(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"ajustement_id": str(mouvement.pk)}


def _inventaire_compter(membre, payload, *, occurred_at, appareil_id):
    inventaire = compter_inventaire(
        membre, payload, occurred_at=occurred_at, appareil_id=appareil_id
    )
    return {"inventaire_id": str(inventaire.pk), "lignes": inventaire.lignes.count()}


def _inventaire_valider(membre, payload, *, occurred_at, appareil_id):
    inventaire, valide = valider_inventaire(
        membre, payload.get("inventaire_id"), occurred_at=occurred_at, appareil_id=appareil_id
    )
    return {"inventaire_id": str(inventaire.pk), "deja_valide": not valide}


def _remboursement_enregistrer(membre, payload, *, occurred_at, appareil_id):
    r = enregistrer_remboursement(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"remboursement_id": str(r.pk), "solde_apres": r.solde_apres}


def _depense_enregistrer(membre, payload, *, occurred_at, appareil_id):
    d = enregistrer_depense(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"id": str(d.pk), "version": d.version}


def _caisse_cloturer(membre, payload, *, occurred_at, appareil_id):
    c = cloturer_caisse(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"jour": c.jour.isoformat(), "ecart": c.ecart, "version": c.version}


def _produit_enregistrer(membre, payload, *, occurred_at, appareil_id):
    produit = enregistrer_produit(membre, payload, occurred_at=occurred_at, appareil_id=appareil_id)
    return {"id": str(produit.pk), "version": produit.version}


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
    "stock.ajuster": _stock_ajuster,
    "inventaire.compter": _inventaire_compter,
    "inventaire.valider": _inventaire_valider,
    "remboursement.enregistrer": _remboursement_enregistrer,
    "depense.enregistrer": _depense_enregistrer,
    "caisse.cloturer": _caisse_cloturer,
    "produit.enregistrer": _produit_enregistrer,
    "categorie.enregistrer": _referentiel(CategorieSerializer, "categorie", "catalogue.modifier"),
    "unite.enregistrer": _referentiel(UniteSerializer, "unite", "catalogue.modifier"),
    "fournisseur.enregistrer": _referentiel(
        FournisseurSerializer, "fournisseur", "fournisseurs.gerer"
    ),
}
