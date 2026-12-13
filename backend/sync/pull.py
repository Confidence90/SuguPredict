"""Pull : état à jour des entités modifiées depuis un curseur."""

from boutiques.models import Membre
from boutiques.permissions import role_autorise
from catalogue.models import Categorie, Produit, Unite
from stock.models import StockProduit
from tiers.models import Client, Fournisseur


def _categorie(o):
    return {"id": str(o.pk), "nom": o.nom, "ordre": o.ordre, "archive": o.archive}


def _unite(o):
    return {
        "id": str(o.pk),
        "code": o.code,
        "libelle": o.libelle,
        "decimale": o.decimale,
        "archive": o.archive,
    }


def _produit(o):
    return {
        "id": str(o.pk),
        "nom": o.nom,
        "nom_recherche": o.nom_recherche,
        "categorie_id": str(o.categorie_id) if o.categorie_id else None,
        "unite_id": str(o.unite_id),
        "code_barres": o.code_barres,
        "prix_vente": o.prix_vente,
        "prix_achat_moyen": o.prix_achat_moyen,
        "seuil_minimum": str(o.seuil_minimum),
        "archive": o.archive,
    }


def _stock(o):
    return {"produit_id": str(o.produit_id), "quantite": str(o.quantite)}


def _client(o):
    return {
        "id": str(o.pk),
        "nom": o.nom,
        "telephone": o.telephone,
        "plafond_credit": o.plafond_credit,
        "solde_du": o.solde_du,
        "dette_depuis": o.dette_depuis.isoformat() if o.dette_depuis else None,
        "archive": o.archive,
    }


def _fournisseur(o):
    return {
        "id": str(o.pk),
        "nom": o.nom,
        "telephone": o.telephone,
        "delai_livraison_jours": o.delai_livraison_jours,
        "archive": o.archive,
    }


def _membre(o):
    # L'empreinte du PIN n'est envoyée que pour les membres qui peuvent autoriser une remise
    # au-delà du plafond (gérants) : le caissier la vérifie sans réseau (SP-31).
    autorise = role_autorise(o.role, "ventes.remise_hors_plafond")
    return {
        "id": str(o.pk),
        "nom": o.utilisateur.nom_complet,
        "role": o.role,
        "prefixe_recu": o.prefixe_recu,
        "actif": o.actif,
        "pin_empreinte": o.pin_hache if autorise and o.actif and o.pin_hache else None,
    }


ENTITES = {
    "categorie": (Categorie.objects.all(), _categorie),
    "unite": (Unite.objects.all(), _unite),
    "produit": (Produit.objects.all(), _produit),
    "stock": (StockProduit.objects.all(), _stock),
    "client": (Client.objects.all(), _client),
    "fournisseur": (Fournisseur.objects.all(), _fournisseur),
    "membre": (Membre.objects.select_related("utilisateur"), _membre),
}

# Ordre d'application conseillé sur le téléphone, pour respecter les clés étrangères.
ORDRE = ["membre", "unite", "categorie", "fournisseur", "client", "produit", "stock"]


def changements_depuis(boutique, depuis, limite):
    from .models import Changement

    page = list(
        Changement.objects.filter(boutique=boutique, seq__gt=depuis).order_by("seq")[: limite + 1]
    )
    encore = len(page) > limite
    page = page[:limite]
    seq_max = page[-1].seq if page else depuis

    # Une entité modifiée plusieurs fois dans la page n'est envoyée qu'une fois, dans son état
    # actuel, à la place de son dernier changement.
    derniers = {}
    for c in page:
        derniers[(c.entite, c.entite_id)] = c

    par_entite = {}
    for entite, entite_id in derniers:
        par_entite.setdefault(entite, []).append(entite_id)
    objets = {}
    for entite, ids in par_entite.items():
        if entite not in ENTITES:
            continue
        qs, _ = ENTITES[entite]
        for o in qs.filter(boutique=boutique, pk__in=ids):
            objets[(entite, o.pk)] = o

    resultats = []
    for c in sorted(derniers.values(), key=lambda c: c.seq):
        objet = objets.get((c.entite, c.entite_id))
        if objet is None:
            continue
        resultats.append(
            {
                "seq": c.seq,
                "entite": c.entite,
                "id": str(c.entite_id),
                "operation": c.operation,
                "version": c.version,
                "donnees": ENTITES[c.entite][1](objet),
            }
        )
    return resultats, seq_max, encore
